---
tags: [relion, finding]
code: F01
status: DONE
wp: [K2]
---
# F01 — Backprojection and wavg kernels (launch geometry, not atomics)

## Summary
`cuda_kernel_backproject3D` and `cuda_kernel_wavg` were slow because of their launch geometry: both launched one block per fine orientation, i.e. 8–48 blocks per particle on a 24-SM GPU. K2 tiles the work over (pixel tile × orientation), giving 384–856 blocks with unchanged per-pixel arithmetic. Kernel time fell 13–23× for BP and 16–44× for wavg. Atomics were not the limit; no atomic-aggregation work is planned.

Original hypothesis (not confirmed): BP's 24 atomics per pixel (3 arrays × 8 trilinear corners) and wavg's 3 atomics per pixel per orientation were contention-bound.

## Evidence
Code at afdd816:
- BP 24-atomic block: `BP.cuh:355-399`; duplicate in `cuda_kernel_backproject3D_SGD` (`BP.cuh:407`, atomics `607-649`); 2D BP 12 atomics/pixel at `BP.cuh:155-169`.
- wavg: grid over orientations (`wavg.cuh:126`), translation loop `wavg.cuh:124`, 3 atomics per pixel `wavg.cuh:147-149`.
- FP64 builds emulate atomics with a CAS loop (`cuda_device_utils.cuh:8-18`).

Measured (nsys kernel time per particle, pad 1, before → after K2):

| regime | BP (µs) | BP speedup | wavg (µs) | wavg speedup |
|---|---|---|---|---|
| L5 | 659 → 29 | 22.6× | 338 → 7.7 | 43.9× |
| L4 | 325 → 17 | 18.8× | 162 → 5.4 | 29.9× |
| G3 | 248 → 20 | 12.6× | 138 → 8.6 | 16.1× |

- Before K2, BP + wavg were 38 % of GPU kernel time in the L3 workload (BP 25 %, wavg 13 %).
- E-step (j8, 10 repeats): L5 −13.8 %, L4 −9.5 %, G3 unchanged. Lead re-check at L5: 2.976 → 2.500 s.
- Correctness: angle and shift differences 0, Δpmax 2.7e-4 (GPU-atomics noise level), map FSC ≥ 0.9999999939.

## Proposed change / implementation
K2 (done; part of `relion-opt-v1`):
- 2D grid of (pixel tile × orientation); each block compacts the significant translations with an ordered ballot, then accumulates per pixel.
- Only the order of the atomic adds changes.
- `RELION_BP_IMPL=orig` and `RELION_WAVG_IMPL=orig` restore the original kernels in the same binary.

Still on the original kernels: subtomograms (DATA3D), SGD backprojection, 2D backprojection, and launches with more than 65535 orientations or more than 4000 translations.

## Expected impact
- Realised: see Evidence. The E-step gain is much smaller than the kernel gain because the E-step is host-bound (GPU busy ≈50 % at j8).
- In L3 under MPS with 4 followers, BP + wavg no longer limit the local iterations.
- Further reductions belong to [[SRC-F29-Orientation-Binned-Backprojection|F29-Orientation-Binned-Backprojection]] (fewer scatters) and [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]] work package A6 (wavg as a GEMM).

## Gate / tests
- Passed: L1 kernel replay; L2 compare_runs in all four regimes within the pad-1 thresholds; L3 acceptance rule (see [[SRC-03-Results|03-Results]]).
- Before upstreaming: a short 2D classification run (`--K 5 --iter 1`), because the REF3D=false wavg template is used there; extend the tiled kernels to the cases listed above if those workloads matter.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F29-Orientation-Binned-Backprojection|F29-Orientation-Binned-Backprojection]] · [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]] · [[SRC-F25-Specialization-Fusion-Graphs|F25-Specialization-Fusion-Graphs]]
