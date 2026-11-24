---
tags: [relion, finding]
code: F27
status: OPEN
wp: [T1]
---
# F27 — GPU M-step and the fixed per-iteration overhead

## Summary
The M-step reconstruction (`BackProjector::reconstruct`) runs on the CPU, and the backprojected volume is copied GPU→CPU every iteration. At pad 1, box 256 it measures ≈0.8 s per iteration, part of a fixed per-iteration overhead (setup, accuracy estimate, M-step, write) that is ≈28 % of the optimised 137 s run and does not shrink with particle count. Linking multithreaded FFTW did not reduce it, so the overhead is not FFT-bound. Work package T1 (cuFFT port, volume resident on the GPU) must start with a profile of what the M-step actually spends time on.

## Evidence
Code at afdd816:
- `BackProjector::reconstruct` (`backprojector.cpp:1382`); with the default `skip_gridding` (`ml_optimiser.cpp:591, 1086`) the direct path at `backprojector.cpp:1510` is taken and the iterative preweighting loop (`1615`, `gridding_nr_iter` = 10) does not run; `griddingCorrect` at `1802`. No CUDA branch inside `reconstruct`.
- The E-step backprojection is on the GPU; the volume is fetched with `getMdlData` (`ml_optimiser_mpi.cpp:1712`) before the CPU reconstruction, and the new reference is uploaded again for the next E-step.
- Standard FFTW builds are single-threaded: the threading hooks are under `#ifdef MKLFFT`.

Measured (137 s benchmark run, n5 j4, MPS, 16 iterations, per-iteration averages):

| item | s/iteration | per run |
|---|---|---|
| expectation setup | ≈0.44 | 7.0 s |
| accuracy estimate + sampling update | ≈0.53 | 8.5 s |
| M-step | ≈0.77 | 12.1 s |
| write | ≈0.19 | 2.8 s |
| combine ([[SRC-F03-MPI-Combine|F03-MPI-Combine]]) | ≈0.1 | 1.5 s |

- Total fixed overhead ≈38 s of 137 s (≈28 %); particle loops 78 s; final iteration 14 s; startup 6 s.
- Multithreaded FFTW (H3): 138.3 s vs 137.0 s; M-step 12.5 vs 12.1 s per run → rejected.
- H1 (parallel accuracy estimation) is already merged; the accuracy estimate is still ≈0.5 s per iteration.

## Proposed change / implementation
1. **Profile first:** time the sub-stages of the M-step (decenter/window, FFTs, `griddingCorrect`, FSC/tau2/σ² updates, symmetrisation, volume transfers) and of expectation setup, on pad 1 and pad 2.
2. **T1:** port the hot parts of `reconstruct` to cuFFT, keep the volume on the GPU (8 GB fits box 256 padded volumes in FP32; test FP32 accumulation against CPU FP64), keep the CPU path as fallback.
3. Related candidates in the same overhead (separate decisions in [[SRC-02-Roadmap|02-Roadmap]]): overlap reference FT and projector upload with the previous M-step; accuracy estimation on the GPU or only every second iteration.

## Expected impact
Model estimates: the overhead scales with padded voxel count — ×8 at pad 2, ≈×4 at box 400 and ≈×13 at box 600 (pad 1 → same pad) — and with the number of classes, so the GPU M-step matters most for large boxes, pad 2 and Class3D. On the beta-gal benchmark removing the whole M-step would save ≤12 s (≤9 %). The 10-iteration preweighting loop runs only with `--dont_skip_gridding`, which would multiply the M-step FFT work.

## Gate / tests
- Profile report before any port (go if the portable part is ≥5 % of wall time on a target configuration).
- L0: numerical equivalence on a dumped `wsum_model` (map rel. diff ≤ 1e-4 in FP32 vs CPU).
- L2: M-step timer at box 256 and a synthetic padded box 400.
- L3: acceptance rule in [[SRC-03-Results|03-Results]].

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F03-MPI-Combine|F03-MPI-Combine]] · [[SRC-F13-VDAM-Ideas|F13-VDAM-Ideas]]
