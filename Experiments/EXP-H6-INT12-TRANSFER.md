---
type: "experiment"
id: "EXP-H6-INT12-TRANSFER"
title: "TRPV5-50K final-map transfer passes on opt/int12"
issues: ["[[H6]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-TRPV5-50K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "strict-pass"
performance_verdict: "not-scored-historical-control"
provenance: "measured"
source_shas: ["3aa22d60c0b1a18e7990354980a0ae44d2e647df", "3b93b77b6fbde30b6d4094e4713757ed7853a2e7"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/qualify-h6-transfer.sh", "runs/BacklogReview-20261206/H6-opt-int12-transfer/build-receipt.txt", "runs/BacklogReview-20261206/H6-opt-int12-transfer/input-receipt.txt", "runs/BacklogReview-20261206/H6-opt-int12-transfer/run.log", "runs/BacklogReview-20261206/H6-opt-int12-transfer/runmon.csv", "runs/BacklogReview-20261206/H6-opt-int12-transfer/gate.txt", "runs/BacklogReview-20261206/H6-opt-int12-transfer/iterations.md", "runs/BacklogReview-20261206/H6-opt-int12-transfer/iterations.json", "runs/BacklogReview-20261206/H6-opt-int12-transfer/fsc.svg", "runs/BacklogReview-20261206/H6-opt-int12-transfer/deleted_files.txt", "runs/EMPIAR-10256/int5-50k-r1/run/pp/postprocess.star"]
---

# TRPV5-50K final-map transfer passes on opt/int12

Full from-scratch TRPV5-50K auto-refine on `builds/H14c` (`opt/int12`, `3b93b77b`), three MPI ranks, four threads per follower, pad 1. Verified executable, particle stack, STAR, starting map and mask hashes. Same postprocessing recipe and dataset mask as the pinned v9 reference. Eighteen ordinary updates, then the joined all-data iteration; exit 0 and both final half-maps present. The two arms are from different sessions.

| Run | Corrected masked FSC 0.143 (Å) | FSC 0.5 (Å) | Launcher wall (s) |
|---|---:|---:|---:|
| Historical v9 `3aa22d60` | 3.6268 | 4.2110 | 1514.6 |
| `opt/int12` `3b93b77b` | 3.6292 | 4.2084 | 1264.5 |
| Delta (candidate − v9) | +0.00246 | −0.00255 | not a matched timing comparison |

Grid matched. Mean corrected FSC Δ over shells 60–120: −0.00212. Both the one-sided 0.10 Å gate and the strict gate pass. This qualifies transfer of final-map quality to the broad-posterior specimen. It does not resolve the clock-confounded one-update timing attribution in [[EXP-H6-INT11-REPLAY]] and is not a paired performance claim. The full per-iteration report and FSC overlay live with the experiment; intermediate maps were removed via the recorded cleanup manifest.
