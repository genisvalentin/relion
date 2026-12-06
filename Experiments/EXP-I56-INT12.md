---
type: "experiment"
id: "EXP-I56-INT12"
title: "Same-binary prep-stream comparison on the barrier-fixed candidate"
issues: ["[[I56]]", "[[H13]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "strict-pass"
performance_verdict: "no-repeatable-gain"
provenance: "measured"
paired_n: 3
wall_delta_pct: 0.30
source_shas: ["3b93b77b6fbde30b6d4094e4713757ed7853a2e7"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/qualify-h14c-i56.sh", "runs/BacklogReview-20261206/report-h14c-i56.sh", "runs/BacklogReview-20261206/I56-current/build-receipt.txt", "runs/BacklogReview-20261206/I56-current/ab.log", "runs/BacklogReview-20261206/I56-current/summary.txt", "runs/BacklogReview-20261206/I56-current/fsc.svg"]
---

# Prep-stream comparison on the barrier-fixed candidate

Same `builds/H14c` binaries, n3, pinned FIX-BG-L3 inputs/layout, AC and performance EPP. One discarded warm-up and three alternating/reversed j8 pairs. Only `RELION_PREP_PRIORITY=1` changes in the j8 comparison. Additional j12/j16 opt-in arms are unpaired screens. All eight refinements returned zero and reached the joined final iteration. All passed both corrected masked FSC gates, strict too, against the pinned v1 baseline (the three off arms also scored separately).

| Pair | Off wall (s) | On wall (s) | Off global E-step (s) | On global E-step (s) |
|---|---:|---:|---:|---:|
| A (off, on) | 67.1 | 66.8 | 14.70 | 15.02 |
| B (on, off) | 66.1 | 66.5 | 14.63 | 14.74 |
| C (off, on) | 66.3 | 66.5 | 14.54 | 14.96 |

Median paired wall difference **+0.30%** (−0.45% to +0.61%); the on arm of pair C had 0.26 s of CPU throttling. j12/j16 on: **68.7 / 71.2 s**, slower in the global phase. j8 remains fastest. Keep `RELION_PREP_PRIORITY=1` opt-in and do not claim any speedup from it. The default `opt/int12` (`3b93b77b`) is **66.3 s median (66.1–67.1 s), 9.06×** against 601.0 s. This is a stability roll-up, not a speedup credited to the barrier.

Per-iteration Markdown and JSON tables are saved in all eight `paired/<arm>` directories. `fsc.svg` overlays pair A. The postprocessing summary is in `ab.log`; `summary.txt` records the verified pair estimator.
