---
type: "experiment"
id: "EXP-H7-S10"
title: "H7-S10 device-resident particle transforms and CTF: per-pass and weighted-sum image arrays built on the GPU, no transform downloads; FIX-BG-L3 79.5 -> 74.6 s at j8 (-6.2%, local -10%, global -8%), 74.4 s at j12; L2 bitwise-checked, gates pass"
issues: ["[[H7]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
paired_n: 2
wall_delta_pct: -6.2
source_shas: ["5284576447cdd525a13f1f71fb3533e7d2df2e66", "90c1a860b2a1c3ab62caa35942049121ee645634", "4c5b31a9fe6ada1e8f84965efcf0d8e939522414"]
harness_shas: []
artifact_paths: ["runs/H12/chain10.sh", "runs/H12/chain10.out", "runs/H12/build_s10b.out", "runs/H12/s10l2.out", "runs/H12/s10l2m2.out", "runs/H12/s10l2m1.out", "runs/H12/s10ab.out", "runs/H12/union_share.py"]
---

# H7-S10 device-resident particle transforms and CTF

**Issue:** [[H7]] (S10, design in the issue). Evidence that motivated it: [[EXP-H7-COPYPAD]] (H2D bytes are on the critical path of the local loop, +70 us per MB per particle). Branch `wp/H7-s10` (worktree `src/wt/H7S10`) on `opt/int9` @ `4c5b31a9`; build `builds/H7S10` @ `52845764`.

## Change

`normalizeAndTransformImage` already produces both image transforms (unmasked for the reconstruction, masked for alignment) on the GPU at the current image size. Upstream then downloads them into `op.Fimg_nomask` / `op.Fimg` (double), and the host rebuilds and uploads, for every pass, `Fimg_` (windowed image x pixel correction) and `corr_img` (Minvsigma2 x CTF^2 x scale^2) for the coarse and fine passes, and `Fimgs` (masked + unmasked), `ctfs` and `Minvsigma2s` for the weighted sums.

- **Kept on the device** (`src/acc/cuda/h7s10.cuh`, `OptimisationParamters::s10`): both transforms (float2) and the particle's CTF (`op.Fctf`, double, uploaded once; for CTF-premultiplied data this is already CTF^2 as the host uses it).
- **Minvsigma2 cache** per worker (`MlOptimiserCuda::s10minv`, one E-step): float arrays keyed by optics group, image size and kind. Kind 1 = weighted sums: storeWeightedSums sets the DC term of `op.local_Minvsigma2` to 1/(sigma2_fudge*sigma2_noise[0]) before building `Minvsigma2s`, so its array differs from the pass array of the same size at element 0 (the first check run caught this, `s10l2.out`).
- **Two kernels** build the arrays with the host operation sequence (`__ddiv_rn`/`__dmul_rn`/`__fmul_rn`, `windowFourierTransform` index map): `cuda_kernel_s10_pass` (coarse/fine, also used by the A2 batched coarse driver) and `cuda_kernel_s10_sws`; `Minvsigma2s` is a device-to-device copy from the cache.
- **Mode 1 (default)** skips the two transform downloads and every host loop that built these arrays; `op.Fimg`/`op.Fimg_nomask` keep only their dimensions (all `precalculateShiftedImagesCtfsAndInvSigma2s` reads in the GPU path) and are filled on demand from the device copies if a pass cannot be served (`h7s10EnsureHost`). The host stream synchronisations are unchanged.
- **Scope:** CUDA, 2D single-image particles, one body, no helical, not the CC iteration, no odd Zernike / multiple MTFs, not the converged `do_use_reconstruct_images` branch; everything else runs the upstream path. `RELION_H7_S10=0` restores the uploads; `=2` builds both, compares every element bitwise and aborts on any difference.
- **Bytes per local particle at 202 px:** about -0.8 MB H2D (+0.16 MB CTF upload) and -0.33 MB D2H.

## L2 parity (same binary, `runs/H7/s8/l2.sh`)

| Regime | mode 2 vs 0 | mode 1 vs 0 |
|---|---|---|
| L5 (local) | poses identical; MaxValue 83, LL 4, NormCorr 5 differ (GPU float level) | poses identical; 83 / 4 / 4 |
| G3 (global, A2) | poses identical; 297 / 336 / 8 | poses identical; 284 / 316 / 2 |
| RE2 (broad global) | poses identical; 177 / 458 / 3, NrOfSignificantSamples 1 (by 1) | poses identical; 166 / 439 / 3 |

In mode 2 every device-built array (4,096-8,191 per regime) matched the host-built one bitwise, so the remaining differences are the run-to-run GPU float drift of the other kernels.

## FIX-BG-L3 A/B (same session, same binary, `runs/H12/s10ab.out`)

| Arm | Wall (s) | it2 | Global it3-10 (s) | Local it11-20 (s) | CPUs used | Throttled (s) |
|---|---|---|---|---|---|---|
| base j8 (`RELION_H7_S10=0`) | 80.1 / 78.9 | 12.06 / 12.05 | 18.26 / 17.89 | 31.39 / 30.63 | 9.35 / 9.12 | 0.1 / 0.5 |
| **S10 j8** | **75.0 / 74.2** | 12.09 / 12.02 | 16.71 / 16.58 | 28.01 / 27.70 | 9.21 / 9.29 | 0.1 / 0.2 |
| S10 j12 | **74.4** | 12.51 | 16.95 | 27.44 | 11.45 | 11.0 |
| S10 j16 | 76.1 | 12.83 | 17.64 | 27.98 | 12.73 | 14.5 |

- **j8: 79.5 -> 74.6 s (-6.2%)**; local -3.15 s (-10.2%), global -1.43 s (-7.9%). The local gain matches the copy-pad slope of [[EXP-H7-COPYPAD]] (~1 MB less copy traffic per particle ≈ 70 us x 45,010 particle-iterations).
- **j12 is the fastest arm (74.4 s, 8.08x vs 601.0 s)**; j16 gains nothing more because the container's 16-CPU quota throttles (14.5 s).
- **Gates:** all arms PASS vs session base and vs the pinned v1 baseline (0.143 and 0.5 deltas within -0.0025..+0.0015 A; strict PASS).

## Decision

Merge as `opt/int10` (default on).
