---
tags: [relion, finding]
code: F25
status: OPEN
wp: [Q1, A3, A6, A7]
---
# F25 — Kernel specialisation, fusion and CUDA Graphs

## Summary
All problem dimensions of RELION's kernels are runtime arguments, there is no fusion across the ~20 kernels per particle, no NVRTC, no CUDA Graphs, and no fast-math anywhere. This finding is the enabling layer of the batched tensor-core E-step ([[F24-TensorCore-GEMM-Batching]]): a fused significance epilogue (F25-S1), wavg + backprojection fusion (F25-S2), shape-specialised variants (F25-S3), CUDA Graphs (F25-S4) and arch-native builds with confined fast-math (F25-S5). Only the F25-S5 Ada slice (Q1) is independent of cluster A.

## Evidence
Code at afdd816:
- Templates cover only structural flags and tile sizes: `diff2_coarse<REF3D, DATA3D, block_sz, eulers_per_block, prefetch_fraction>` (`diff2.cuh:23`), `diff2_fine` (`:192`), `wavg<REFCTF, REF3D, DATA3D, block_sz>` (`wavg.cuh:13`), `backproject3D<DATA3D, CTF_PREMULTIPLIED>` (`BP.cuh:174`); tile `#define`s at `cuda_settings.h:92-141`.
- Runtime index math per pixel (`x = pixel % imgX`, `diff2.cuh:73-82, 156-166`; `wavg.cuh:59-66`); projector dimensions passed by value (`acc_projectorkernel_impl.h:15-31`).
- No `nvrtc`, `cudaGraph` or `StreamBeginCapture` in `src/`. Arch fallback 50/75 unless `CUDA_ARCH` is set (`CMakeLists.txt:188-202`); fast-math flags appear only in comments (`cmake/BuildTypes.cmake:106-131`); `--default-stream per-thread` is in the base flags (`BuildTypes.cmake:6`).
- Convert-to-weights chain with host round trips: `getMaxOnDevice` (`acc_ml_optimiser_impl.h:2200`) → `exponentiate` (`2207`) → `filterGreaterZero` (`2240`) → sort (`2269`) → `arrayOverThreshold` (`2330-2344`).
- Texture interpolation (`cudaFilterModeLinear`, `acc_projector_impl.h:96`) already uses 9-bit fixed-point weights, a precedent for reduced-precision tolerance.
- Fast-math candidates: `sincosf` in `translatePixel` (`cuda_device_utils.cuh:110, 124`), `__frsqrt_rn` in the CC path.

Measured context: per particle (L5, before Q5) 63 syncs, 59 memcpy, ~70 events ([[F08-Stream-Syncs]]). K1 showed that new kernels must reproduce the original FMA order (`__fmaf_rn`/`__fmul_rn`): different contraction changed some diff2 values by up to 1e-3 relative because `r2` is truncated to int.

## Proposed change / implementation
- **F25-S1 → A3:** fused coarse epilogue: per-particle running min, exp, weight sum and the adaptive_fraction cut by a two-pass log-spaced histogram select (exact up to bin granularity plus one conservative bin). Removes ~7 kernels, the sort and ≥3 host syncs per particle per class; replaces the CPU exact-selection idea of the old F04 (the GPU path already uses a device radix sort + scan).
- **F25-S2 → A6:** wavg and backprojection fused, keeping the per-orientation weighted image in shared memory; removes the `wdiff2s` D2H and class-stream syncs (`acc_ml_optimiser_impl.h:3441-3454`).
- **F25-S3 → A7:** dispatch shape-specialised variants using `imgX`, `imgY`, `image_size`, `maxR`, padded `translation_num`, `padding_factor`, mode and precision as compile-time constants. Prefer a small AOT bucket table keyed by device capability and actual shape, including box size; pad shapes to multiples of 16 px and compile only the variants selected by this run. Runtime specialization is appropriate after the box size and device are known, and can be refreshed when RELION advances to a larger box between iterations. Cache compiled variants by (device architecture, shape, mode, precision, compiler/toolkit); include compile latency and code-cache size in the cost model. Compare against precompiled kernels for typical box sizes and a generic fallback for uncommon shapes. NVRTC is optional, not required: the compile-once-at-run-start path is safer than per-iteration JIT; only JIT a newly encountered shape if its expected reuse amortises compile cost. Reject per-iteration recompilation when the shape has not changed.
- **F25-S4 → A7:** capture the stable per-batch sequence once per (iteration, shape and device) and replay; needs event-based ordering (Q5b), stable buffer addresses, and branching moved into device epilogues. Re-capture only when shape, batch size, pointer topology, or control-flow signature changes. Compare graph setup/re-capture cost with saved launch overhead by box size; small boxes may not amortise graph overhead.
- **F25-S5 → Q1 (Ada slice):** sm_89-only build; `__sincosf`/`-ftz` confined to a specialised translation-phase helper so the default FP32 path stays bit-stable. Hopper/Blackwell (`sm_90a`, wgmma, clusters + DSMEM, `sm_100a`) is untestable on the test GPU.

## Expected impact
Model estimates: F25-S1 weights/sync stage 3–5× (≈10 % → 2–3 % of E-step); F25-S3 +15–30 % on CUDA-core kernels and needed to keep MMA utilisation >50 % across K = 226…13 585; F25-S4 +5–15 % at small boxes; F25-S5 (Ada) +5–10 %. These are hypotheses, not hardware-independent guarantees. Validate dispatch policy on every target architecture and representative box sizes: compare compile-at-start, cached AOT variants, and generic kernels; include compile/JIT and graph-capture overhead in end-to-end timings. Do not create a new variant per iteration unless shape actually changes and remaining reuse amortises its cost.

## Gate / tests
- L1: specialised vs generic kernels, ms/particle and bit-difference (identical up to FMA contraction order; verify on captured inputs).
- L2: per-stage timers, launches per particle, CPU time; poses, pmax and significant sets within thresholds. The fused epilogue's significant set must match the FP32 baseline.
- L3 at cluster-A milestones.

## Links
[[02-Roadmap]] · [[03-Results]] · [[F24-TensorCore-GEMM-Batching]] · [[F08-Stream-Syncs]] · [[F01-BP-Wavg-Atomics]] · [[F20-Branch-and-Bound]]
