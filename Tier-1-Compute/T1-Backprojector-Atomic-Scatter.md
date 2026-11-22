---
tags: [relion, cuda, optimization, tier-1]
status: proposed
impact: high
risk: medium
files: [src/acc/cuda/cuda_kernels/BP.cuh, src/acc/cuda/cuda_kernels/wavg.cuh, src/acc/cuda/cuda_kernels/cuda_device_utils.cuh]
---
# T1: Backprojector and Wavg Atomic Scatter — 24 Atomics/Pixel, Severe Contention

> [!warning] Revision round 6 (2026-11-21)
> **Split.**
> - The BP atomics fix is durable (work package Q3); BP is never a GEMM.
> - The wavg warp-reduce is an optional interim (Q4), dead after A6.
> - The new #29, orientation-binned backprojection, attacks the same bottleneck ([[04-Revision-Round-6]] §3).


## Bottleneck & Root Cause (with exact file:line references)

**BP.cuh (`cuda_kernel_backproject3D`)**: for every output pixel that projects inside the volume, the kernel issues **24 `cuda_atomic_add` calls** (3 output arrays x 8 trilinear-interpolation corners). Scatter addresses `z*mdl_x*mdl_y + y*mdl_x + x` are determined by the rotation matrix applied to each input pixel -> effectively random 3D positions, causing zero coalescing on atomic writes and L2 thrashing (model volume can be ~1 GB for a 300^3 box at 3 arrays x 4B).

BP.cuh:233–274 (one of 3 arrays shown):
```cpp
cuda_atomic_add(&g_model_real[z0*mdl_x*mdl_y + y0*mdl_x + x0], dd000 * real);
// ... 7 more corners x 3 arrays = 24 total atomics per pixel
```

**wavg.cuh (`cuda_kernel_wavg`)**: for each output pixel, every orientation block writes three accumulated values to the *same* pixel address:
```cpp
// wavg.cuh:97-100
cuda_atomic_add(&g_wdiff2s_XA[pixel],    s_sumXA[tid]);
cuda_atomic_add(&g_wdiff2s_AA[pixel],    s_sumA2[tid]);
cuda_atomic_add(&g_wdiff2s_parts[pixel], s_wdiff2s_parts[tid]);
```
With `orientation_num` blocks (potentially thousands), every pixel address accumulates `orientation_num x 3` atomics — maximal contention (unlike BP's random scatter, wavg's addresses are shared across all blocks).

**Double-precision atomic emulation** (cuda_device_utils.cuh:7–18): with `ACC_DOUBLE_PRECISION`, each atomic add becomes a CAS retry loop that can serialize thousands of writes under contention:
```cpp
unsigned long long int* address_as_ull = (unsigned long long int*)address;
unsigned long long int old = *address_as_ull, assumed;
do {
    assumed = old;
    old = atomicCAS(address_as_ull, assumed,
                    __double_as_longlong(val + __longlong_as_double(assumed)));
} while (assumed != old);
```

## Current Code Pattern

```cpp
// BP.cuh:174-275 — cuda_kernel_backproject3D inner loop
XFLOAT dd000 = mfz * mfy * mfx;
cuda_atomic_add(&g_model_real  [z0*mdl_x*mdl_y + y0*mdl_x + x0], dd000 * real);
cuda_atomic_add(&g_model_imag  [z0*mdl_x*mdl_y + y0*mdl_x + x0], dd000 * imag);
cuda_atomic_add(&g_model_weight[z0*mdl_x*mdl_y + y0*mdl_x + x0], dd000 * Fweight);
// ... dd001, dd010, dd011, dd100, dd101, dd110, dd111 x 3 arrays = 24 total
```
```cpp
// wavg.cuh:95-101 — 3 atomics per pixel per orientation block, grid = orientation_num blocks
cuda_atomic_add(&g_wdiff2s_XA   [pixel], s_sumXA[tid]);
cuda_atomic_add(&g_wdiff2s_AA   [pixel], s_sumA2[tid]);
cuda_atomic_add(&g_wdiff2s_parts[pixel], s_wdiff2s_parts[tid]);
```

## Proposed Optimization Strategy (with concrete C++/CUDA pseudocode or patch diff)

**Strategy A — Wavg: warp-reduce before global atomic (32x contention reduction):**
```cpp
// Replace wavg.cuh lines 95-101 with a butterfly reduce + single-lane write:
XFLOAT sumXA_warp  = s_sumXA[tid];
XFLOAT sumA2_warp  = s_sumA2[tid];
XFLOAT wdiff2_warp = s_wdiff2s_parts[tid];
for (int offset = 16; offset > 0; offset >>= 1) {
    sumXA_warp  += __shfl_xor_sync(0xffffffff, sumXA_warp,  offset);
    sumA2_warp  += __shfl_xor_sync(0xffffffff, sumA2_warp,  offset);
    wdiff2_warp += __shfl_xor_sync(0xffffffff, wdiff2_warp, offset);
}
if ((tid & 31) == 0 && pixel < image_size) {
    cuda_atomic_add(&g_wdiff2s_XA   [pixel], sumXA_warp);
    cuda_atomic_add(&g_wdiff2s_AA   [pixel], sumA2_warp);
    cuda_atomic_add(&g_wdiff2s_parts[pixel], wdiff2_warp);
}
```

**Strategy B — BP: warp-convergent atomic aggregation (Ampere+ `__reduce_add_sync` / `__match_any_sync`):**
```cuda
unsigned mask = __match_any_sync(0xffffffff, target_addr);
int leader = __ffs(mask) - 1;
XFLOAT aggregate = __reduce_add_sync(mask, contribution);
if ((tid & 31) == leader)
    cuda_atomic_add(&g_model_real[target_addr], aggregate);
```

**Strategy C — BP: per-block staging buffer** for model volumes where a block-local accumulation buffer is feasible; each block accumulates into its own staging region (no contention), followed by a merge pass. Tradeoff: ~2x global memory bandwidth for zero atomic contention.

**Strategy D — Wavg: pixel-parallel restructure** (grid = image_size blocks, each processing all orientations for one pixel sequentially) — eliminates atomics entirely; viable when `orientation_num >> translation_num` (fine pass).

## Validation & Numerical Stability Risks

- **Strategy A**: changes summation order (tree vs atomic) -> <=1 ULP x log2(orientation_num) difference; negligible effect on FSC. Risk: low.
- **Strategy B**: same values, different write order; requires CUB/warp-intrinsic support (sm_70+). Risk: medium (implementation complexity).
- **Strategy C**: identical arithmetic, different memory layout; increases memory footprint. Risk: low-medium.
- **Strategy D**: different access pattern may change L1/L2 hit rates; must benchmark against baseline. Numerical risk: low; performance risk: medium (may regress in some configurations).
- **All strategies**: verify checksum on `g_model_real/imag/weight` (and wdiff2s arrays) after a fixed test dataset run; expect bit-exact (C, D) or max relative error < 1e-5 (A, B).

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
- [[T1-Diff2-Kernel-Memory-Layout]]
- [[T1-Stream-Sync-Bottlenecks]]
