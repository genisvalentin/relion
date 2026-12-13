---
type: "experiment"
id: "EXP-I07-INPUTSTATE"
title: "I07: previous-iteration particle state and half-specific model improve posterior ranking"
issues: ["[[I07]]"]
kind: "diagnostic"
test_layer: "L0"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "calibration-not-cleared"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: []
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/calibrate_i07.py", "runs/BacklogReview-20261206/i07_inputs.sha256", "runs/BacklogReview-20261206/i07_code.sha256", "runs/BacklogReview-20261206/I07/summary.json", "runs/BacklogReview-20261206/I07/particles.csv"]
---

# I07: input-state screen on the historical NumPy harness

**Issue:** [[I07]]. This is a CPU-only diagnostic on the archived tutorial job019, not a run of `opt/int11`. The 50 particles (25 per half) are the same fixed sample as the historical self-check, joined by image identity and half. Both arms use their own half-map from it020 and the same existing approximate local grid. The legacy arm constructs scoring inputs from final combined metadata; the second uses it020 particle offsets, poses and normalization together with the matching it020 half-model's scale, noise and priors. It changes these inputs together, so it does not isolate their individual effects.

| Offline input state | Spearman, pooled | Spearman, half 1 | Spearman, half 2 | Median pmax | Mean absolute pmax error | Within 0.9375° |
|---|---:|---:|---:|---:|---:|---:|
| Legacy | −0.054 | −0.105 | 0.034 | 0.353 | 0.189 | 49/50 |
| it020 state | 0.521 | 0.428 | 0.629 | 0.314 | 0.148 | 49/50 |

RELION's stored median pmax for these particles is 0.436. The legacy arm reproduces the archived result. Using the proper input state improves ranking and mean absolute error but moves the median farther from the reference. The preset approximate grid and production candidate/normalisation differences were not corrected by this experiment. The 50 particles are development samples, not independent confirmation. **Do not clear M0 or unblock M1/M2.** Use same-call production scores, priors, grid and significant sets before attempting independent calibration.
