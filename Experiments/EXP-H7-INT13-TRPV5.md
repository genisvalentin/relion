---
type: "experiment"
id: "EXP-H7-INT13-TRPV5"
title: "TRPV5-50K final-map transfer on opt/int13"
issues: ["[[H7]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-TRPV5-50K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "strict-pass"
performance_verdict: "not-scored-historical-control"
provenance: "measured"
source_shas: ["3aa22d60c0b1a18e7990354980a0ae44d2e647df", "3b93b77b6fbde30b6d4094e4713757ed7853a2e7", "bca0d4902e7a69d68285e1650ff2ddab2f587e12", "3b5f1654c19226f79a765a97ff484d834c02de19"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/qualify-h7-int13-transfer.sh", "runs/BacklogReview-20261206/H7-int13-transfer/build.txt", "runs/BacklogReview-20261206/H7-int13-transfer/TRPV5/input-receipt.txt", "runs/BacklogReview-20261206/H7-int13-transfer/TRPV5/run.log", "runs/BacklogReview-20261206/H7-int13-transfer/TRPV5/gate.txt", "runs/BacklogReview-20261206/H7-int13-transfer/TRPV5/iterations.json", "runs/BacklogReview-20261206/H7-int13-transfer/TRPV5/fsc.svg", "runs/BacklogReview-20261206/H7-int13-transfer/TRPV5/deleted_files.txt", "runs/BacklogReview-20261206/H7-int13-transfer/TRPV5/run/pp/postprocess.star", "runs/BacklogReview-20261206/H6-opt-int12-transfer/run/pp/postprocess.star", "runs/EMPIAR-10256/int5-50k-r1/run/pp/postprocess.star"]
---

# TRPV5-50K final-map transfer on opt/int13

From-scratch [[FIX-TRPV5-50K]] refinement: n3/j4, pad 1, default feature settings, `builds/H7FineDefault` at `bca0d490` (tree-identical to `opt/int13` at `3b5f1654`). Executable, starting map, mask, stack and particle STAR hashes passed. The run exited 0 in 1275.7 s; both final half maps are present. Postprocessing arguments, including the dataset mask and pixel size (1.059 Å), match both controls except for the map and output paths.

| Comparator | Masked 0.143 (Å) | Masked 0.5 (Å) | Mean corrected FSC, shells 60–120 |
|---|---:|---:|---:|
| `opt/int12` ([[EXP-H6-INT12-TRANSFER]]) | 3.6292 | 4.2084 | 0.11281 |
| Frozen v9 | 3.6268 | 4.2110 | 0.11493 |
| `opt/int13` | 3.6368 | 4.2002 | 0.11313 |
| Δ vs `opt/int12` | +0.00759 | −0.00824 | +0.00032 |
| Δ vs v9 (direct recheck) | +0.01005 | −0.01079 | −0.00180 |

Both grids match; the one-sided 0.10 Å and strict gates pass against each control. This qualifies final-map transfer to the broad-posterior fixture. The wall time is a run receipt, not a matched performance comparison. Intermediate maps were removed; final output and per-iteration reports were retained.
