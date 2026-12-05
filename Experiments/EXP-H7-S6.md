---
type: "experiment"
id: "EXP-H7-S6"
title: "H7-S6 cooperative fiber groups: 8 particles in flight per worker, no gain; hiding waits does not shorten the local-search loop"
issues: ["[[H7]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "within-spread"
provenance: "measured"
source_shas: ["4a3b0f4fb86ddfa770300726a7a74bdc502119bf", "342ae688668593ec8343a4c04290090dc47d09b1"]
harness_shas: []
artifact_paths: ["runs/H7/jsweep.sh", "runs/H7/jsweep.out", "runs/H7/s6/l2.sh", "runs/H7/s6/l2_smoke.out", "runs/H7/s6/floor.sh", "runs/H7/s6/pose_ident.py", "runs/H7/s6/parity.out", "runs/H7/s6/l3.sh", "runs/H7/s6/l3_r1.out", "runs/H7/s6/tim.out", "runs/H7/s6/tim", "runs/H7/s6/cpuprof.sh", "runs/H7/s6/cpuprof_base.out"]
---

# H7-S6: cooperative fiber groups give no gain; hiding waits does not shorten the local-search loop

**Issue:** [[H7]] (design in its section "H7-S6"). Branch `wp/H7-s6-fibers` @ `4a3b0f4f` (worktree `src/wt/H7F`, build `builds/H7F`), base `opt/int6` @ `342ae688`. Every arm uses the same binary: `RELION_H7_FIBERS=0` (base) vs `=8` (eight fibers per worker, local-search iterations only).

## What was built

- **Runtime:** `src/acc/cuda/h7_fiber.{h,cu}`. Each E-step worker leads a group of B pooled threads (fibers) that pass a baton, so only one of them runs host code at a time. Each fiber has its own `MlOptimiserCuda` instance.
- **Parking:** `h7::park(stream)` runs before:
  - every D2H copy into pageable memory (`cuda_mem_utils.h:58,66`);
  - `AccPtr` stream syncs (`acc_ptr.h:1113`);
  - the image-preparation stream syncs (`acc_ml_optimiser_impl.h:1097,1101`);
  - the raw `SigFinalResult` readbacks (`:2493`, `:2790`) and the `min_diff2` readback (`:3811`).
- **Driver:** `MlOptimiserCuda::h7RunJob` (`cuda_ml_optimiser.cu:376`).

## Results

**Correctness (L2-L5, local search, 1000 particles; `parity.out`):**

| Field | Base vs fibers: particles differing (max \|d\|) | Base vs base (`floor.sh`): particles differing (max \|d\|) |
|---|---|---|
| rot, tilt, psi, shifts | 0 | 0 |
| MaxValueProbDistribution | 82 (4.3e-4) | 88 (4.1e-4) |
| NrOfSignificantSamples | 0 | 0 |
| LogLikeliContribution | 3 (0.1) | 3 (0.1) |
| NormCorrection | 4 (1e-6) | 5 (1e-6) |

The fibers add nothing beyond the run-to-run floor of the same binary.

On the L5 regime (one iteration) the fiber arm took 5.03 s vs 4.62 s (single runs; regime timing is not a gate).

**Scheduler activity (one follower, local iterations of FIX-BG-L3):**

| Groups | Jobs | Particles | Parks per particle | Immediate parks | Handoffs per particle | Blocking GPU waits |
|---|---|---|---|---|---|---|
| 44 | 836 | 24,442 | 13.8 | 34% | 9.3 | 780 (cand-1), 736 (cand-2) |

The baton holder almost never had to block on the GPU.

**FIX-BG-L3 ABBA (`l3_r1.out`):**

| Arm | Wall (s) | it2 (s) | Global it3–10 (s) | Local it11–20 (s) |
|---|---|---|---|---|
| base-1 | 100.9 | 13.06 | 25.58 | 41.86 |
| cand-1 | 100.7 | 13.12 | 25.62 | 42.09 |
| cand-2 | 100.3 | 13.07 | 25.30 | 41.92 |
| base-2 | 100.6 | 13.06 | 25.30 | 41.91 |

- **Quality:** FSC strict pass against the session base and the pinned v1 baseline. Largest masked-crossing deltas: 0.143 −0.003 Å, 0.5 −0.003 Å.
- **Timing:** no gain in the local iterations, where the fibers were active.

**Stage timers (`tim.out`, `tim/`, whole run, thread CPU summed over a follower's workers).**

- The two logs print the followers in different orders, so blocks are paired by call count: half A has 46,662 and half B 47,859 particle-iterations.
- The fibers act only in it11–20, so whole-run deltas understate their effect on those iterations.

| Stage | Base CPU (s), A / B | Fibers CPU (s), A / B | Change, A / B |
|---|---|---|---|
| `accDoExpectationOneParticle` (total) | 216.3 / 220.5 | 226.2 / 230.3 | +4.6% / +4.4% |
| weight conversion, coarse (contains readback syncs) | 35.9 / 36.2 | 27.4 / 27.6 | −24% / −24% |
| weight conversion, fine (contains readback syncs) | 28.8 / 29.4 | 21.2 / 21.6 | −26% / −27% |
| prior selection (host only) | 5.76 / 6.08 | 6.86 / 7.03 | +19% / +16% |
| image read (host only) | 2.24 / 2.28 | 3.31 / 3.33 | +48% / +46% |
| shift precompute (host only) | 1.61 / 1.65 | 2.91 / 2.96 | +81% / +80% |
| host prep for weighted sums | 10.5 / 10.7 | 16.1 / 16.6 | +54% / +55% |
| coarse diff2, host side | 18.5 / 18.9 | 23.1 / 23.6 | +25% / +25% |
| fine diff2, host side | 17.7 / 18.1 | 23.4 / 23.8 | +32% / +31% |
| mask/normalise/FFT | 48.3 / 49.4 | 55.7 / 56.5 | +15% / +15% |

In the base, workers are blocked in syncs for 28.7% / 29.0% of their time inside `accDoExpectationOneParticle` (wall 303.2 / 310.5 thread-s vs CPU 216.3 / 220.5 s). CPU per particle-iteration is 4.64 / 4.61 ms in the base and 4.85 / 4.81 ms with fibers. Both figures include CUDA API calls and any spin inside synchronisation calls.

**Thread sweep on the head (`jsweep.out`, `builds/I59` = `opt/int6` @ `342ae688`; user flag, diagnostic):**

| `--j` | Wall (s) | Global it3–10 (s) | Local it11–20 (s) |
|---|---|---|---|
| 4 | 102.0 / 100.6 | 25.80 / 25.34 | 42.45 / 41.82 |
| 6 | 93.8 | 22.88 | 38.44 |
| 8 | 91.7 | 22.24 | 37.29 |

## Conclusion

**Measured:**

- With eight particles in flight per worker, the blocking waits almost disappear (780 GPU waits in 24,442 particles), yet the local iterations are unchanged.
- Host-only stages use 16–81% more CPU with fibers. Only the stages that contain the readback syncs use less.
- More host threads shorten the loop: `--j 8` gives local −11.5% and wall −9.5%.

**Interpretation (not a direct measurement):** with the waits hidden, each follower's four baton slots fill with host work. That work is larger with fibers (cache churn across eight particles per core, plus 9.3 thread handoffs per particle whose wake-up cost was not measured), and the loop stays where it was. MPS (−18%, [[EXP-X10-LOCAL]]) shortens the blocked time itself without adding host work.

**Wait removal is now falsified three times:** H7-S1 (the waits moved), H7-S3a (+3.5%) and S6 (0%). The remaining lever in H7 is **less host work per particle**.

**Decision:** S6 not merged. The branch stays as an opt-in reference.

**Next H7 step:**

1. Profile host CPU in the local iterations with nsys process-tree sampling, which works here as root. The first attempt (`cpuprof.sh`) failed only on an unsupported nsys option (`--sampling-frequency`).
2. Cut host work per particle where it is spent. Candidates:
   - fewer CUDA API calls per particle (one submission per stage for a batch of particles);
   - images prepared and kept on the device (S2);
   - device-side significance and job lists (S3).
