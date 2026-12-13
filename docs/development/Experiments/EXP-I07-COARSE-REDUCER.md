---
type: "experiment"
id: "EXP-I07-COARSE-REDUCER"
title: "Same-call CUDA likelihood coarse posterior reduction pilot"
issues: ["[[I07]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "coarse-reducer-pass-m0-not-cleared"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["b779f5978ae3b56de4e4c58f8e43870c0913c66f", "659582ab3941ed6de53f896689a76d9400adb753"]
harness_shas: []
artifact_paths: ["runs/I07/capture-pilot.sh", "runs/I07/replay-coarse.py", "runs/I07/same-call-coarse-v1/build.txt", "runs/I07/same-call-coarse-v1/g3/run.log", "runs/I07/same-call-coarse-v1/g3/capture", "runs/I07/same-call-coarse-v1/g3/replay.txt", "runs/I07/same-call-coarse-v1/bg/run.log", "runs/I07/same-call-coarse-v1/bg/capture", "runs/I07/same-call-coarse-v1/bg/replay.txt"]
---

# Same-call CUDA likelihood coarse posterior reduction pilot

Hash-verified `I07Capture` (`659582ab`, H15 base) captured the first eight particle IDs for single-class, single-body likelihood coarse calls. Each record has the pre-weight absolute scores, device minimum, orientation and translation log priors and zero masks, then produced weights, significant mask, argmax, max/sum and a completion receipt. A NumPy reducer independently reconstructed the normalized weights and threshold decisions from the capture. This tests the scoring-to-posterior boundary, not the upstream scoring implementation.

| Run | Calls (half 1 / 2) | Candidates per call | Max normalized-weight L1 | Max abs pmax error | Min significance Jaccard |
|---|---:|---:|---:|---:|---:|
| G3, single-process L2 | 8 (5 / 3 input subset labels) | 774,144 | 4.00e-10 | 4.24e-8 | 1.0 |
| Shortened beta-gal, gold-standard n3/j8 | 8 (3 / 5) | 24,192 | 5.02e-8 | 1.72e-8 | 1.0 |

Both refinement subprocesses returned 0. All 16 calls matched the nonzero support, argmax and significant mask; the reducer self-test also covers a capped tied cutoff and zero-prior / below-minimum exclusions. The beta-gal run is a diagnostic, not an L3 FSC result. No time was scored. The experiment does not yet reconstruct the exact production candidates, Fourier inputs, or local fine posterior. Keep M0 open and do not unblock M2 from this result.
