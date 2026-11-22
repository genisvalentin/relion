---
tags: [relion, cuda, optimization, tier-1]
status: proposed
impact: low
risk: high
files: [src/acc/settings.h, src/acc/cuda/cuda_kernels/cuda_device_utils.cuh, src/acc/acc_projectorkernel_impl.h, src/acc/acc_projector_impl.h]
---
# T1: FP16/BF16/Tensor Core Feasibility for Diff2 and Projector Kernels

> [!warning] Revision round 6 (2026-11-21)
> **Superseded by #24.** The fast-math remainder moved to #25 (work package Q1).


> **SUPERSEDED IN PART (2026-11-21) by [[T1-TensorCore-GEMM-Diff2-Batched-Particles]].** The verdicts "Tensor Cores not applicable" and "FP16 unsafe" hold only for the *current* algebraic form, where the particle is divided by the CTF and `(ref - shifted)^2` is formed per pixel. Once the square is expanded, the data whitened, and the CTF applied on the particle side, the cross term is a dense GEMM. FP16 inputs with FP32 accumulation then give errors of about 0.01-0.07 log-likelihood units, with a certifiable bound. The fast-math and storage remarks below remain valid.

## Bottleneck & Root Cause (with exact file:line references)

RELION's GPU kernels are entirely single-precision (`XFLOAT = float`, src/acc/settings.h:13; `double` only if `ACC_DOUBLE_PRECISION` is set, settings.h:7). Texture hardware always uses float32 regardless of `XFLOAT`:
```cpp
// via cuda_projector.cu / acc_projector_impl.h
cudaChannelFormatDesc desc = cudaCreateChannelDesc(32, 0, 0, 0, cudaChannelFormatKindFloat);
```
Phase computation in `translatePixel` (cuda_device_utils.cuh:107–116) uses `sincosf` in float mode:
```cpp
__device__ __forceinline__ void translatePixel(...) {
    XFLOAT s, c;
#ifdef ACC_DOUBLE_PRECISION
    sincos( x * tx + y * ty, &s, &c );
#else
    sincosf( x * tx + y * ty, &s, &c );
#endif
    tReal = c * real - s * imag;
    tImag = c * imag + s * real;
}
```
Diff2 accumulation sums `image_size` terms (e.g. 65536 for a 256x256 image) per orientation (diff2.cuh:132–135).

## Confirmed: Particle FP16 Storage Already Exists — and Is Strictly an I/O Boundary, Never a Compute Precision

Direct follow-up check (no delegation), prompted by: "RELION already saves particles in FP16. Does it also compute in FP16?" Verified against the same commit.

**Yes, particle stacks can already be written in FP16 — this is a real, user-facing Extract-job option, not a movie-only feature:**
```cpp
// src/preprocessing.cpp:57
write_float16 = parser.checkOption("--float16", "Write in half-precision 16 bit floating point numbers (MRC mode 12), instead of 32 bit (MRC mode 0).");
// src/preprocessing.cpp:1343, 1370, 1372 — particle stack write calls honor this flag:
Ipart.write(fn_img, -1, false, WRITE_OVERWRITE, write_float16 ? Float16 : Float);
```
This genuinely halves disk bytes/pixel for particle stacks (2 bytes vs. mode 2's 4 bytes) — a real, uncomplicated storage saving, unlike the complex-mode disk-space question resolved in [[T1-Precomputed-Fourier-Particle-Stacks]].

**No, it does not compute in FP16 — confirmed the conversion is strictly at the read/write byte boundary, with an immediate, unconditional upcast to the full compute type.** `castPage2T()` (`src/image.h:582`), the generic on-disk-bytes-to-in-memory-array converter, handles the `Float16` case as:
```cpp
// src/image.h:~716 — read path: every on-disk half value is upcast the instant it enters memory
case Float16: {
    float16 *ptr = (float16 *)page;
    for (size_t i = 0; i < pageSize; i++)
        ptrDest[i] = (T)half2float(ptr[i]);   // T is RFLOAT (float or double) — never half
    break;
}
```
```cpp
// src/image.h:~747 — write path: the reverse cast happens only at the moment bytes hit disk
case Float16: {
    float16 *ptr = (float16 *)page;
    for (size_t i = 0; i < pageSize; i++)
        ptr[i] = float2half((float)srcPtr[i]);
    break;
}
```
`half2float`/`float2half` (`src/float16.h:97, 145`) are referenced **only** from these two `image.h` cast functions — nowhere else in the codebase. RELION's universal compute type, `RFLOAT`, is hardcoded to `float` or `double` and never half-precision:
```cpp
// src/macros.h:71-72 (RELION_SINGLE_PRECISION, the default) / :76-77 (double build)
#define RFLOAT float   // or: #define RFLOAT double
```
Every downstream array — `MultidimArray<RFLOAT>` real-space images, `MultidimArray<Complex>` (built on `tComplex<RFLOAT>`, `src/complex.h:26`) Fourier transforms, CTF arrays, diff2/wavg/backprojection accumulators, and the GPU-side `XFLOAT` (confirmed `float` in the section above) — is built on this type. **FP16 in RELION today is purely an I/O compression format: it reduces disk bytes and (marginally) read bandwidth, with zero effect on arithmetic precision, because every value is widened to full precision before a single FLOP touches it.**

**Why this does not change the verdict on FP32->FP16 compute, reached above.** Storage precision and compute precision are different failure modes, and tolerating one does not imply tolerating the other:
- *Storage* quantization (FP16's ~3-4 significant decimal digits) is a one-time, bounded loss applied once per pixel value, before any arithmetic.
- *Compute* in FP16 would introduce **new** rounding error at every arithmetic operation, compounding across the ~tens-of-thousands-of-term diff2 summation and the complex-multiply phase shifts already analyzed above — this is summation drift and catastrophic cancellation, not input quantization, and it gets strictly worse the longer the arithmetic chain, regardless of how precisely the inputs were originally stored. A particle tolerating FP16 *storage* says nothing about whether a 65536-term FP16 *running sum* would silently drop small increments once the partial sum grows large relative to them (exactly the "accumulation dynamic range" failure mode already identified above) — these are independent effects.
- If anything, the existence of `--float16` particle storage is weak **supporting** evidence for the one precision-reduction idea already endorsed above: storing the *reference model* in BF16 for the `no_tex3D` fallback path (compute still in FP32) is a storage-only change in the same spirit as `--float16` particles, not a compute-precision change — consistent with, not contradicted by, this finding.

## Current Code Pattern

| Component | Precision | Location |
|---|---|---|
| Reference model storage (texture path, default) | float32 (forced) | acc_projector_impl.h, `cudaChannelFormatKindFloat` |
| Reference model storage (no-texture fallback) | XFLOAT (float) | cuda_device_utils.cuh:49-96 |
| Euler matrices | XFLOAT (float) | diff2.cuh:24, s_eulers shared mem |
| Translation phase (sincos) | XFLOAT (float) | cuda_device_utils.cuh:112 |
| Diff2 accumulation | XFLOAT (float) | diff2.cuh:132 |
| CTF values | XFLOAT (float) | BP.cuh:63, wavg.cuh:65 |
| Double-precision atomic add | double (CAS loop) | cuda_device_utils.cuh:7-18 |

## Proposed Optimization Strategy (with concrete C++/CUDA pseudocode or patch diff)

**Assessment: FP16 is NOT safe for RELION's core computation. BF16 offers narrow storage benefit only. Tensor Cores are not applicable.**

Why FP16 fails:
1. **Phase accuracy** — for a 1 Angstrom shift in a 300-pixel box, the sincos argument range is ~3.14 rad; FP16's ~0.1% relative error on sin/cos translates to ~0.001 pixel phase error, which at 3 Angstrom resolution over a 300-pixel box exceeds the gold-standard FSC criterion.
2. **Diff2 catastrophic cancellation** — `diff_real = ref_real - shifted_real` can be 10-100x smaller than each term for high-probability orientations; FP16's 10-bit mantissa loses the 3-4 significant digits needed to discriminate orientation scores.
3. **Accumulation dynamic range** — summing ~65536 terms can overflow FP16's max (65504) for typical high-frequency-content datasets.

Why BF16 fails for compute (narrow storage use only): BF16 keeps float32's 8-bit exponent (no overflow) but its 7-bit mantissa (~2 decimal digits) is unsuitable for sub-ULP phase accumulation. It could be used ONLY for the `no_tex3D` fallback reference-model storage path, with all interpolation arithmetic still done in FP32:
```cpp
// HYPOTHETICAL — no_tex3D fallback with BF16 storage, FP32 compute:
__device__ XFLOAT no_tex3D_bf16(__nv_bfloat16* mdl, XFLOAT xp, ...) {
    XFLOAT d000 = __bfloat162float(mdl[z0*mdlXY + y0*mdlX + x0]);
    // ... remaining 7 corners, all interpolation math in FP32 ...
    return dxy0 + (dxy1 - dxy0)*fz;
}
```
Benefit: halves model memory bandwidth for the fallback path only (texture path, the default, already benefits from hardware L2 caching). Not recommended as a priority.

Tensor Cores: not applicable — diff2 is a scatter-reduce (`sum(ref-img)^2`) over Fourier coefficients, not a GEMM/CONV pattern; no shared-data reuse across rows to form a matrix multiply.

**Safe, narrow precision opportunity — fast math intrinsics (non-critical paths only):**
```diff
// cuda_device_utils.cuh:107
-    sincosf( x * tx + y * ty , &s, &c );
+    __sincosf( x * tx + y * ty , &s, &c );  // 4 ULP max error, ~2x faster
```
```diff
// diff2.cuh CC-score variant:
-    cuda_atomic_add(&g_diff2s[...], -(s_weight[0] / (block_sz * sqrtf(s_norm[0]))));
+    cuda_atomic_add(&g_diff2s[...], -(s_weight[0] * __frsqrt_rn(s_norm[0]) / block_sz));
```

## Validation & Numerical Stability Risks

- FP16/BF16 for computation: risk **high**. Phase errors would corrupt high-resolution signal. Do not pursue.
- BF16 reference-model storage (no_tex3D only): risk **medium**; ~0.4% interpolation error, acceptable for coarse pass only, unacceptable for fine pass — would require per-pass storage.
- `__sincosf` fast math: risk **low**; 4 ULP error at typical cryo-EM shift magnitudes is below the half-pixel accuracy target. Validate via unchanged 3D-FSC curve.
- `__frsqrt_rn`: risk **low** for the CC scoring mode specifically; validate CC scores within 1e-4 relative tolerance.

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
- [[T1-Diff2-Kernel-Memory-Layout]]
- [[T1-Stream-Sync-Bottlenecks]]
