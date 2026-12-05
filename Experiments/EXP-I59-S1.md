---
type: "experiment"
id: "EXP-I59-S1"
title: "I59-S1: deferred accuracy estimate and parallel sigma2 initialisation, both bitwise (BG L3 -2.0%)"
issues: ["[[I59]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["342ae688668593ec8343a4c04290090dc47d09b1", "23373f04f991464034894905b468a46b0a0f26fa", "ea7a05a88575073813ccb2031a902d5f4a95d840"]
harness_shas: []
artifact_paths: ["runs/I59/i59.sh", "runs/I59/i59.out", "runs/I59/i59-r1.out", "runs/I59/q", "runs/I59/q1"]
---

# I59-S1: two exact overlaps on the serial path

**Issue:** [[I59]]. Base: `opt/int6` @ `ea7a05a8` ([[EXP-I49-S4]]). Branch `wp/I59-serial` (`src/wt/I59`), build `builds/I59`.

Script: `runs/I59/i59.sh`. It runs a check arm, L2 parity, then FIX-BG-L3 ABBA plus a timer arm, all on the same binary. The base arm sets `RELION_I59_ACCASYNC=0 RELION_I59_SIGMAPAR=0`.

## Changes

- **Deferred accuracy estimate:** when this iteration's `updateAngularSampling()` provably does not read the accuracies, follower 1 computes them on a background thread during the particle loop. It joins and broadcasts before the end-of-E-step barrier. Details are in [[I59]].
- **Parallel sigma2 initialisation:** per-image work runs in parallel; the sums are accumulated in the serial particle order.

## Results

**Check arm** (`RELION_I59_ACCASYNC=2 RELION_I59_SIGMAPAR=2`; the synchronous reference runs beside each deferred estimate):

- Deferred iterations: 13 of 20 estimates (iterations 2–8, 10, 12, 14, 15, 17 and 19). All 13 are bitwise identical in `acc_rot`, `acc_trans`, `mymodel.acc_*` and `orientability_contrib`.
- sigma2 sums: `Mavg`, `sigma2_noise` and `sumw_group` bitwise identical.
- The join waited 0.000 s in all 13 deferred iterations.

**L2, same binary, base vs candidate:** G3 and RE2 poses identical; ΔLL ≤ 4.4e-4; map rel diff 2.3e-6 / 4.6e-7 (float floor).

**FIX-BG-L3 ABBA:**

| Session | Build | Base (s) | Candidate (s) | Δ |
|---|---|---|---|---|
| r1 | `23373f04` (also had lazy BP zeroing, later removed) | 102.4 / 102.4 | 100.0 / 99.9 | −2.45 s |
| r2 (final) | `342ae688` | 101.8 / 102.3 | 100.3 / 100.4 | −1.7 s |

- All 4 pairs favour the candidate (−1.5 to −2.5 s); the spread is about 0.4 s.
- `relopt itercmp`, expectation: −2.3 / −2.0% (r1), −1.3 / −1.5% (r2); schedules identical.
- Gates: strict pass vs the session base and vs the pinned v1 baseline (largest coarsening +0.003 Å at 0.143).
- `initialise()` on rank 1: 4.30 → 3.80 s.

**Rejected part: lazy BP zeroing.** `wsum_model.initZeros` stayed at 0.38–0.43 s, because the M-step `unpack` reallocates the BP arrays and the next resize zero-fills them anyway. It was removed in `342ae688`.

## Decision

Accept. `opt/int6` was fast-forwarded to `342ae688`; head build `builds/I59`.

The remaining serial items with exact fixes are [[I49]] work:

- **Device reference handoff:** convert the device reference straight into the projector textures (`AccProjector::initMdl` costs ≈ 33 ms per iteration in host conversion, interleaving and three pageable copies). Also keep `PPref` allocated across iterations, so the D2H lands in warm pages (`Faux` ≈ 51 ms per iteration).
- **`getDownsampledAverage` as an ordered gather:** parallel over destination planes, same addition order (`compareTwoHalves` 1.39 s).
