---
type: "experiment"
id: "EXP-I49-S1"
title: "I49 S0/S1: serial-phase split on FIX-BG-L3 and the GPU double-precision reconstruct chain (default on in opt/int6)"
issues: ["[[I49]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["0e678133d17e497aaa156b8b4a970931a590c78a", "584ef42a59c96adf40cde82d4548e6c8f1dbf10a"]
harness_shas: []
artifact_paths: ["runs/I49"]
---

# I49 S0/S1 — GPU reconstruct chain and the serial-phase split

**Issue:** [[I49]]. Base v9 (`opt/int5` @ `3aa22d60`). Branch `wp/I49-mstep` (`src/wt/I49`), build `builds/I49`. Scripts `runs/I49/s0.sh` (split + check mode), `runs/I49/s1.sh` (qualification).

## What was built

- **Serial-phase timers** (`src/i49_timer.h`, env `RELION_MSTEP_TIMERS=1`, totals per rank at exit): scopes around every serial step of `MlOptimiserMpi::iterate()` (combine, symmetrise, join, FSC, maximization, solvent flattening, writes), the E-step set-up (`setFourierTransformMaps`, `wsum_model.initZeros`, `malloc_trim`) and the reconstruct sub-steps; the `computeFourierTransformMap` phase markers are routed to the same registry.
- **GPU reconstruct chain** (`src/acc/cuda/i49_recon.cu`, called at the top of `BackProjector::reconstruct`): double precision, element by element the CPU direct path (`skip_gridding`): regularised weight (tau2, `minres_map`), radial weight floor (per-shell sums, deterministic warp-ordered histograms), division, window into the padded FFT layout with `CenterFFTbySign`, cuFFT Z2D, real-space window and normalisation, `softMaskOutsideMap` (default radius/width; background average by fixed-order reduction) and `griddingCorrect`. Serves `do_map` true and false (unregularised half maps); falls back to the CPU path for gridding iterations, `weight_out`, other interpolators, single precision, no device on the rank, or too little free device memory (`cudaMemGetInfo` check). Default on; `RELION_I49_RECON=0` restores the CPU path, `=2` runs both and prints `I49_CHECK` lines.
- **Solvent-mask cache** (`MlOptimiser::solventFlatten`): the mask depends only on fixed settings (file name or particle diameter, pixel size, edge width, helical settings, box), so it is built or read once per process. Bitwise identical; `RELION_I49_MASKCACHE=0` rebuilds it every iteration.

## Results

**Exactness (check mode, BG L3, 41 reconstructions, r_max 16–128):** GPU vs CPU double map max |diff| / max |map| ≤ 1.44e-13 (rms diff ~2e-16), shapes identical. L2 same-binary on/off: G3 and RE2 (box 360) identical poses and offsets, ΔLL at the float floor (≤ 4.4e-4), written maps max rel diff 2.1e-6 / 5.7e-7 (float32 storage; 85% / 77% of voxels bit-identical).

**Serial-phase split, CPU path (rank 1, whole run, 21 iterations; `runs/I49/s0`):** maximization 18.2 s, of which reconstruct 16.5 s (`windowToOridimRealSpace` incl. iFFT and soft mask 11.4 s, `griddingCorrect` 3.5 s, decenter/regularise/divide 1.6 s); expectation set-up 5.7 s (`setFourierTransformMaps` 5.3 s, of which `computeFourierTransformMap` 4.0 s on the existing GPU path); `applyPointGroupSymmetry` 2.6 s; solvent flattening 2.3 s; writes 4.5 s; `compareTwoHalves` 1.4 s; per-particle loop 80.7 s.

**GPU path (timers arm of `runs/I49/s1`):** chain 117 ms per call (22 calls: kernels + Z2D 59 ms, D2H of the map 32 ms, H2D of data/weight 16 ms, malloc/free 10 ms; both followers concurrently) vs 600–1000 ms on the CPU. maximization 18.2 → 3.7 s per run; solvent flattening 2.3 → 0.6 s.

**FIX-BG-L3, same binary, one session, AC (ABBA):**

| arm | wall s | gate vs off-1 (Δ0.143 / Δ0.5 Å) |
|---|---|---|
| off-1 (`RELION_I49_RECON=0 RELION_I49_MASKCACHE=0`) | 127.7 | — |
| on-1 (defaults) | 111.2 | +0.003 / +0.002, pass, strict pass |
| on-2 | 110.6 | +0.003 / +0.000, pass, strict pass |
| off-2 | 127.4 | +0.003 / +0.002 (repeat spread) |

**−16.7 s (−13.1%)**; on arms vs pinned v1 baseline also pass (strict).

## What remains in the serial phases (GPU path, rank 1, per run)

writes 4.2 s; `setFourierTransformMaps` 4.8 s (allocator + semaphore + upload `INIT1` 2.4 s, D2Z 0.5 s, the host copy `Irefp` ≈ 1.2 s); `applyPointGroupSymmetry` 2.5 s; maximization 3.7 s (chain 2.6 s); `compareTwoHalves` 1.4 s; `maximizationOtherParameters` 0.6 s. These are the I49-S2/S3 targets.

## Decision

Accept: merged default-on as `opt/int6` @ `0e678133` (fast-forward of `wp/I49-mstep` onto v9; build `builds/I49` is tree-identical). Transfer runs (TRPV5, RIB) at the next release.
