---
type: "experiment"
id: "EXP-H6-INT11-REPLAY"
title: "TRPV5-50K order-6 replay: opt/int11 slower than v9 in two pairs, with different GPU clocks"
issues: ["[[H6]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-TRPV5-50K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "checkpoint-audit-only"
performance_verdict: "slower-in-screen-clock-confounded"
provenance: "measured"
paired_n: 2
wall_delta_pct: 5.43
source_shas: ["3aa22d60c0b1a18e7990354980a0ae44d2e647df", "442e4d98002a4cae99227d09f1384d97649fd267"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/replay_h6.sh", "runs/BacklogReview-20261206/score_h6.py", "runs/BacklogReview-20261206/H6/receipt.txt", "runs/BacklogReview-20261206/H6/summary.json", "runs/BacklogReview-20261206/H6/fsc.md", "runs/BacklogReview-20261206/H6/base1/run.log", "runs/BacklogReview-20261206/H6/cand1/run.log", "runs/BacklogReview-20261206/H6/cand2/run.log", "runs/BacklogReview-20261206/H6/base2/run.log"]
---

# TRPV5-50K order-6 replay: opt/int11 vs v9

**Decision owner:** [[H6]]. **Scope:** one continued update from the same frozen v6 trunk's it017 checkpoint, not a full refinement. Verified checkpoint and executable receipts; `builds/A9` (`3aa22d60`) vs `builds/H14b` (`442e4d98`), three MPI ranks, `--j 4`, pad 1, no MPS. One discarded A9 warm-up followed by A/B/B/A, untraced, AC power and performance EPP. All arms returned zero and processed the same 49,988 particles with identical half-set assignment. it017 is the rewritten starting checkpoint, not a computed update.

| Build / arm | Update | In-run resolution (Å) | HEALPix order | Active box | E-step (s) | Launcher wall (s) | Median SM MHz |
|---|---:|---:|---:|---:|---:|---:|---:|
| v9 warm-up | 18 | 4.236 | 6 | 192 | 113.895 | 118.2 | 1725 |
| v9 base1 | 18 | 4.236 | 6 | 192 | 114.098 | 118.7 | 1740 |
| int11 cand1 | 18 | 4.236 | 6 | 192 | 119.679 | 123.5 | 1620 |
| int11 cand2 | 18 | 4.236 | 6 | 192 | 121.673 | 125.5 | 1627.5 |
| v9 base2 | 18 | 4.236 | 6 | 192 | 112.935 | 117.5 | 1755 |

**Screen verdict:** +4.04% / +6.81% launcher wall, median +5.43%; E-step +4.89% / +7.74%, median +6.31%. Neither cgroup CPU throttling nor memory-limit events increased in these runs, but GPU clocks and board power differed systematically: candidate medians 1620–1627.5 MHz and ~25.1 W vs 1740–1755 MHz and 29.5–29.9 W on v9. The observed slowdown warrants a transfer check; it is not a feature-level attribution or a qualified code regression. Changing only the source branch changes several paths at once.

**Science sanity check:** median pmax ~0.105 and median/p90 significant counts 21/50 in every arm. Neither matched pair had a >1° pose change; the largest was 0.8585° (v9 repeat: 0.6049°). Each pair had one offset difference >0.5 Å (max 0.672 Å; v9 repeat max 0.475 Å). Raw in-run FSC crosses 0.143 at ~3.6405 Å and 0.5 at ~4.2006 Å for all four scored arms. This is not exact parity or the corrected masked final-map gate. No full-refinement transfer claim is made.

![[H6-it18-fsc.svg]]

Keep H6 open for a comparable-clocks repeat/profile and end-to-end transfer qualification of a settled integration candidate; the already shipped BP8/FD1 result remains as recorded in [[EXP-H6-BP8]].
