---
type: "experiment"
id: "EXP-I49-S4"
title: "I49 S4: E-step set-up/teardown split; semaphore narrowing, symmetry-seam precompute, recycled writer images (BG L3 -2.9%)"
issues: ["[[I49]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["62434f0b17838dc73e2408e2e980a7ac646c0e1c", "5ba80a81ca6dd50133b6737ea617b48fb94b692d", "ea7a05a88575073813ccb2031a902d5f4a95d840"]
harness_shas: []
artifact_paths: ["runs/I49/s4", "runs/I49/s4.sh", "runs/I49/s4.out", "runs/I49/s4diag.sh", "runs/I49/s4diag.out", "runs/I49/s4chk.sh", "runs/I49/s4chk.out"]
---

# I49 S4: what is left outside the particle loop, and three host fixes

**Issue:** [[I49]]. Base: `opt/int6` @ `1ef32cd1` ([[EXP-I49-S2]]). Branch: `wp/I49-s4` (`src/wt/I49c`), build `builds/I49c`. Scripts:

- `runs/I49/s4diag.sh`: timers only, @ `5ba80a81`.
- `runs/I49/s4.sh`: qualification, @ `62434f0b`.
- `runs/I49/s4chk.sh`: writer byte check.

## Split of the E-step outside the particle loop (`s4diag`, rank 1, 105.3 s run)

New `RELION_MSTEP_TIMERS` scopes in `MlOptimiserMpi::expectation()` and around `initialise()`/`iterate()`.

| Phase | s per run | Note |
|---|---|---|
| `initialise()` | 4.4 | |
| `expectationSetup` | 2.8 | Reference build 2.4 s. Rank 2 then waited 1.2 s at the following barrier, because the SysV semaphore serialises the two followers' builds. |
| `calculateExpectedAngularErrors` | 2.6 | 20 calls. Runs on every rank with that rank's own half reference, so it cannot be split across ranks. |
| `updateAngularSampling` | 1.65 | 1.41 s of it is one call at iteration 13: the HEALPix order-5 seam correction in `HealpixSampling::removeSymmetryEquivalentPoints` (3120 points, O(N²·N_sym) with temporary `Matrix2D` objects). |
| GPU bundle + `setupFixedSizedObjects` | 0.72 | |
| Job-reply waits | 0.26 | |
| `getMdlData` + host sum | 0.36 | |
| Bundle delete | 0.08 | |
| Particle loop | 80.9 | |

M-phase: symmetrisation 1.5 s, FSC 1.4 s, maximization 3.7 s, solvent flattening 0.6 s, writes 1.7 s (of which the 134 MB map copy is 1.4 s).

## Changes (`wp/I49-s4`, all default on)

- **Semaphore narrowing** (`Projector::computeFourierTransformMap`; off with `RELION_I49_SEMNARROW=0`). The cross-process semaphore now covers only "check free memory + reserve this call's memory". That pair stays atomic across the followers that share the device, as the semaphore intends. After it, the followers build concurrently. A follower that finds too little memory still takes the host path.
- **Symmetry-seam precompute** (`removeSymmetryEquivalentPoints`; off with `RELION_I49_SYMSEAM=0`, `=2` runs both and prints `I49_SYMSEAM_CHECK`). Each accepted direction is rotated by the symmetry operators once, when it is accepted, using the same `Matrix` expression. The dot product keeps `dotProduct`'s accumulation order. The result therefore has the same accepted set and order bit for bit.
- **Recycled writer images** (`src/i49_writer.h`; off with `RELION_I49_WRITERPOOL=0`). Up to two written images are reused. `MultidimArray::operator=` keeps the buffer when the shape matches, so the per-iteration copy no longer allocates and faults in 134 MB.
- Diagnostics: E-step scopes, and NVTX ranges per stage scope with `RELION_NVTX_STAGES=1` (used by the [[H7]]-S3 census).

## Results

**Exactness.**

- Seam check (BG L3, both followers): 9 of 9 calls identical (n_in 54/204/792/3120).
- Sampling schedule (HEALPix order and psi step per iteration) is the same in all arms. Offset ranges differ in the 4th decimal between any two runs, base vs base included (non-deterministic statistics).
- Writer check: the first check compared whole files and failed on 11 of 41 maps. The MRC label (header bytes 224–1023) stores the write time, so the comparison straddled second boundaries. The corrected check excludes the label (`s4chk.sh`, build @ `ea7a05a8`): 42 of 42 maps match a fresh-image write byte for byte outside the label. The same run repeated the seam check, 9 of 9 identical.

**FIX-BG-L3, same binary, one session, AC (ABBA):**

| arm | wall s | gate vs base-1 (Δ0.143 / Δ0.5 Å) |
|---|---|---|
| base-1 (`SEMNARROW=0 SYMSEAM=0 WRITERPOOL=0`) | 104.6 | — |
| cand-1 | 102.0 | −0.001 / +0.001, pass, strict pass |
| cand-2 | 101.9 | −0.000 / −0.001, pass, strict pass |
| base-2 | 105.3 | −0.001 / −0.000 (repeat spread) |

**−3.0 s (−2.9%).** Against the pinned v1 baseline both candidates pass (strict).

**Timers (candidate, rank 1):**

- `updateAngularSampling`: 1.65 → 0.075 s.
- Writes: 1.69 → 0.88 s.
- Rank 2's barrier wait after set-up: 1.2 → 0.07 s.
- `expectation()`: 90.3 → 87.4 s.

What remains outside the particle loop on rank 1 (101.8 s run) is 21.6 s:

- `initialise` 4.3 s
- set-up 2.7 s
- angular errors 2.4 s
- maximization 3.7 s
- symmetrisation 1.5 s
- FSC 1.4 s
- writes 0.9 s
- solvent flattening 0.6 s
- GPU bundle set-up 0.7 s
- teardown 0.5 s

The particle loop takes 80.2 s (79%).

## Decision

Accept. `opt/int6` fast-forwarded to `ea7a05a8`. That commit differs from the measured `62434f0b` only in the check-mode comparison. `builds/I49c` is tree-identical to it.
