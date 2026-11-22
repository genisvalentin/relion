---
tags: [relion, cuda, optimization, tier-1]
status: proposed
impact: high
risk: medium
files: [src/acc/cuda/cuda_kernels/diff2.cuh, src/acc/cuda/cuda_kernels/cuda_device_utils.cuh, src/acc/cuda/cuda_settings.h]
---
# T1: Diff2 Coarse Kernel — Shared-Memory Bank Conflicts, Broken `ceilfracf`, and Missing Warp-Reduction

> [!warning] Revision round 6 (2026-11-21)
> **Split.**
> - The `ceilfracf` fix (`cuda_device_utils.cuh:42-45`) is kept as work package Q2.
> - The bank-conflict and block-reduce fixes are superseded by the #24 coarse GEMM; use them only as a stopgap.
> - Line numbers have drifted; see `_review/T1-review.md`.


## Bottleneck & Root Cause (with exact file:line references)

Three distinct performance issues in `cuda_kernel_diff2_coarse` (diff2.cuh:24):

**Bug A — Shared-memory bank conflicts in `s_ref_real/s_imag` read phase.**
The read-phase inner loop (diff2.cuh:124–131) accesses `s_ref_real[eulers_per_block * i + j]` with a stride of `eulers_per_block` between consecutive `i` values. With 32 SMEM banks (4-byte granularity) this causes 2-way bank conflicts whenever `eulers_per_block` is a power of two divisible by 16:

| Configuration | `block_sz` | `eulers_per_block` | `prefetch_fraction` | Stride | Bank conflict |
|---|---|---|---|---|---|
| REF3D | 128 | 16 | 4 | 16 | 2-way |
| DATA3D | 64 | 32 | 4 | 32 | 2-way |
| 2D | 512 | 4 | 2 | 4 | None |

Instantiation confirmed at acc_helper_functions_impl.h:1193 (`REF3D`) and 1174 (`DATA3D`).

**Bug B — `ceilfracf` always over-counts by 1 when `a` is exactly divisible by `b`.**
cuda_device_utils.cuh:42:
```c
__device__ int ceilfracf(T1 a, T2 b) {
    return (int)(a/b + 1);   // BUG: always adds 1 even when remainder==0
}
```
Used at diff2.cuh:57: `int max_block_pass_pixel(ceilfracf(image_size, block_sz) * block_sz)`. When `image_size` is an exact multiple of `block_sz` this computes one wasted iteration over all orientations. The original intrinsic-based version (`__float2int_ru`) was commented out without replacement.

**Bug C — Global atomics instead of warp/block reduction for final diff2 accumulation.**
diff2.cuh:148–151:
```c
for (int i = 0; i < eulers_per_block; i++)
    cuda_atomic_add(&g_diff2s[(blockIdx.x * eulers_per_block + i) * translation_num
                              + tid % translation_num], diff2s[i]);
```
CUB `BlockReduce` was attempted and commented out at diff2.cuh:218 and 490 — confirming this was known but never finished.

## Current Code Pattern

```cpp
// diff2.cuh:46-50 — shared memory layout
__shared__ XFLOAT s_ref_real[block_sz/prefetch_fraction * eulers_per_block];
__shared__ XFLOAT s_ref_imag[block_sz/prefetch_fraction * eulers_per_block];

// diff2.cuh:57 — ceilfracf always adds 1
int max_block_pass_pixel( ceilfracf(image_size, block_sz) * block_sz );

// diff2.cuh:118-131 — read phase: stride-eulers_per_block access -> bank conflicts
for (int i = tid / translation_num;
        i < block_sz/prefetch_fraction;
        i += block_sz/translation_num)
{
    for (int j = 0; j < eulers_per_block; j++) {
        XFLOAT diff_real = s_ref_real[eulers_per_block * i + j] - real;
        diff2s[j] += (diff_real*diff_real + diff_imag*diff_imag) * s_corr[...];
    }
}

// diff2.cuh:148-151 — eulers_per_block global atomics per thread
for (int i = 0; i < eulers_per_block; i++)
    cuda_atomic_add(&g_diff2s[...], diff2s[i]);
```

```c
// cuda_device_utils.cuh:42-45
__device__ int ceilfracf(T1 a, T2 b) {
    return (int)(a/b + 1);  // off-by-one when a%b==0
}
```

## Proposed Optimization Strategy (with concrete C++/CUDA pseudocode or patch diff)

**Fix A — Transpose `s_ref_real` layout to eliminate bank conflicts:**

```diff
-  __shared__ XFLOAT s_ref_real[block_sz/prefetch_fraction * eulers_per_block];
-  __shared__ XFLOAT s_ref_imag[block_sz/prefetch_fraction * eulers_per_block];
+  // Transposed: [eulers_per_block][block_sz/prefetch_fraction], +1 padding
+  __shared__ XFLOAT s_ref_real[eulers_per_block][block_sz/prefetch_fraction + 1];
+  __shared__ XFLOAT s_ref_imag[eulers_per_block][block_sz/prefetch_fraction + 1];

-  s_ref_real[eulers_per_block * (tid/prefetch_fraction) + i] = ...;
+  s_ref_real[i][tid/prefetch_fraction] = ...;

-  XFLOAT diff_real = s_ref_real[eulers_per_block * i + j] - real;
+  XFLOAT diff_real = s_ref_real[j][i] - real;
```

**Fix B — Correct `ceilfracf`:**

```diff
 __device__ int ceilfracf(T1 a, T2 b) {
-    return (int)(a/b + 1);
+    return (int)((a + b - 1) / b);
 }
```

**Fix C — Replace global atomics with CUB BlockReduce / warp shuffle:**

```cpp
typedef cub::BlockReduce<XFLOAT, block_sz> BlockReduce;
__shared__ typename BlockReduce::TempStorage temp_storage;
for (int i = 0; i < eulers_per_block; i++) {
    XFLOAT block_sum = BlockReduce(temp_storage).Sum(diff2s[i]);
    if (tid == 0)
        cuda_atomic_add(&g_diff2s[(blockIdx.x * eulers_per_block + i) * translation_num], block_sum);
    __syncthreads();
}
// For multi-translation case, use warp shuffle reduce across lanes sharing a translation slot.
```

## Validation & Numerical Stability Risks

- **Fix A**: pure memory layout change, no arithmetic change. Risk: low. Validate with checksum of `diff2` output against reference dataset.
- **Fix B**: removes a redundant loop iteration that previously added zero (guarded by bounds check). Risk: medium — must confirm the bounds guard at diff2.cuh:109 still behaves correctly; run full E2E reconstruction test.
- **Fix C**: changes accumulation order -> floating-point non-associativity (tree reduce vs atomic order). Expected difference up to ~1 ULP x log2(block_sz); below RELION's probability-scoring significance threshold. Validate FSC curves are unchanged (within stochastic variation).

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
- [[T1-Stream-Sync-Bottlenecks]]
- [[T1-Mixed-Precision-Feasibility]]
