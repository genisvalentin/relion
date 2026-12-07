---
type: "experiment"
id: "EXP-H7-INT13-RIB"
title: "RIB-30K final-map transfer on opt/int13"
issues: ["[[H7]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-30K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "strict-pass"
performance_verdict: "not-scored-historical-control"
provenance: "measured"
source_shas: ["bca0d4902e7a69d68285e1650ff2ddab2f587e12", "3b5f1654c19226f79a765a97ff484d834c02de19"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/qualify-h7-int13-transfer.sh", "runs/BacklogReview-20261206/H7-int13-transfer/build.txt", "runs/BacklogReview-20261206/H7-int13-transfer/RIB/input-receipt.txt", "runs/BacklogReview-20261206/H7-int13-transfer/RIB/run.log", "runs/BacklogReview-20261206/H7-int13-transfer/RIB/gate.txt", "runs/BacklogReview-20261206/H7-int13-transfer/RIB/iterations.json", "runs/BacklogReview-20261206/H7-int13-transfer/RIB/fsc.svg", "runs/BacklogReview-20261206/H7-int13-transfer/RIB/deleted_files.txt", "runs/BacklogReview-20261206/H7-int13-transfer/RIB/run/pp/postprocess.star", "runs/EMPIAR-10028/baseline-30k-r1/command.sh", "runs/EMPIAR-10028/baseline-30k-r1/pp/postprocess.star"]
---

# RIB-30K final-map transfer on opt/int13

From-scratch [[FIX-RIB-30K]] refinement: n3/j4, pad 1, default feature settings, `builds/H7FineDefault` at `bca0d490` (tree-identical to `opt/int13` at `3b5f1654`). Executable, reference-map, mask and particle STAR hashes passed; the fixture used the existing pinned stack path. The run exited 0 in 1339.0 s; both final half maps are present. The candidate's recorded refine arguments match the frozen `baseline-30k-r1` command except for the output root. Postprocessing arguments, including the dataset mask and pixel size (1.34 Å), match except for the map and output paths. The control is the frozen `postprocess.star`, not a replacement run.

| Comparator | Masked 0.143 (Å) | Masked 0.5 (Å) | Mean corrected FSC, shells 60–120 |
|---|---:|---:|---:|
| Frozen `baseline-30k-r1` | 3.7799 | 4.8118 | 0.55637 |
| `opt/int13` | 3.7791 | 4.8168 | 0.55381 |
| Δ | −0.00084 | +0.00495 | −0.00256 |

The grids match; the one-sided 0.10 Å and strict gates both pass. Wall time is a run receipt, not a matched performance comparison. Intermediate maps were removed; final output and per-iteration reports were retained.
