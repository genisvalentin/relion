---
type: "experiment"
id: "EXP-H7-FINE-BARRIER-L3"
title: "Fine scoring barrier elision: paired beta-gal refinement"
issues: ["[[H7]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "strict-pass"
performance_verdict: "small-gain-near-repeat-spread"
provenance: "measured"
paired_n: 3
wall_delta_pct: -0.92
source_shas: ["5b724019845758b43cd1d2ec8a7c2bc306f1f2cd"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/qualify-h7-fine-barrier.sh", "runs/BacklogReview-20261206/H7-fine-barrier-qual/build.txt", "runs/BacklogReview-20261206/H7-fine-barrier-qual/warm.log", "runs/BacklogReview-20261206/H7-fine-barrier-qual/ab.log", "runs/BacklogReview-20261206/H7-fine-barrier-qual/summary.txt", "runs/BacklogReview-20261206/H7-fine-barrier-qual/fsc.svg"]
---

# Fine scoring barrier elision: paired beta-gal refinement

Same `5b724019` binaries, n3, pad 1 and AC, one discarded warm-up and three same-binary pairs. At j8 only `RELION_H7_FINE_ELIDE_BARRIERS` changes. L2 parity preceded acquisition ([[EXP-H7-FINE-BARRIER-L2]]). Every run completed the joined final iteration. The five opt-in arms passed both final FSC crossings, strict too, vs the session control and pinned v1. Files in `paired/<arm>/` hold the env and clock receipts and per-iteration Markdown/JSON tables.

| Pair | Off wall (s) | On wall (s) | Off E-step total (s) | On E-step total (s) | Off local E-step (s) | On local E-step (s) |
|---|---:|---:|---:|---:|---:|---:|
| A (off → on) | 65.4 | 65.2 | 49.69 | 49.33 | 23.97 | 23.92 |
| B (on → off) | 65.1 | 64.5 | 49.32 | 48.89 | 23.90 | 23.73 |
| C (off → on) | 65.2 | 64.6 | 49.35 | 48.95 | 23.96 | 23.72 |

Median paired wall change **−0.92%** (−0.92 to −0.31%). The effect is small and near normal session spread; all pairs reduced the E-step, by 0.36–0.43 s. GPU SM-clock medians were within 15 MHz in each j8 pair; off A recorded 0.17 s of cgroup throttling. The measured candidate median **64.6 s = 9.30×** (range 64.5–65.2 s), **4.5 s** short of 60.1 s. Off median 65.2 s is the wall-time control, not the earlier 66.3 s from another session. j12/j16 on took **65.5 / 68.0 s** and are unpaired thread-count screens.

Proceed to qualification of the unset, default-on build (`bca0d490`); `RELION_H7_FINE_ELIDE_BARRIERS=0` selects the original path. No integration or release claim from the opt-in comparison.
