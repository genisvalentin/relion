---
type: "experiment"
id: "EXP-H7-FINE-DEFAULT"
title: "Default-on fine scoring: qualification against opt/int12"
issues: ["[[H7]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "strict-pass"
performance_verdict: "neutral-within-spread"
provenance: "measured"
source_shas: ["3b93b77b6fbde30b6d4094e4713757ed7853a2e7", "bca0d4902e7a69d68285e1650ff2ddab2f587e12", "3b5f1654c19226f79a765a97ff484d834c02de19"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/qualify-h7-fine-default.sh", "runs/BacklogReview-20261206/H7-fine-default-qual/H7FineDefault.txt", "runs/BacklogReview-20261206/H7-fine-default-qual/H14c.txt", "runs/BacklogReview-20261206/H7-fine-default-qual/l2.log", "runs/BacklogReview-20261206/H7-fine-default-qual/ab.log", "runs/BacklogReview-20261206/H7-fine-default-qual/summary.txt", "runs/BacklogReview-20261206/H7-fine-default-qual/fsc.svg"]
---

# Default-on fine scoring on FIX-BG-L3

`builds/H7FineDefault` at `bca0d490` against `builds/H14c` at `opt/int12` (`3b93b77b`). Both executable hashes checked. The refined candidate had `RELION_H7_FINE_ELIDE_BARRIERS` **unset**; `=0` retains the original kernels. The default candidate passed L2 in contiguous L5 and checked grouped G3/RE2. Both j8 pairs (control→candidate, candidate→control) and the candidate's j12/j16 arms completed the joined iteration. All candidate arms passed both strict FSC gates against the session reference and pinned v1.

| Arm | Control wall (s) | Candidate wall (s) | Control E-step (s) | Candidate E-step (s) |
|---|---:|---:|---:|---:|
| j8 pair A | 63.9 | 64.2 | 48.59 | 48.75 |
| j8 pair B | 64.0 | 64.2 | 48.57 | 48.70 |
| j12 | — | 65.3 | — | 49.83 |
| j16 | — | 68.8 | — | 53.39 |

Default-on j8 is **64.2 s (9.36× vs pinned 601.0 s)**, 4.1 s short of 10×. Compared with the contemporaneous controls, changes are **+0.47% / +0.31%** (within normal spread); the older 66.3 s is not a matched comparison. SM medians differed by 30 MHz in opposite directions; neither pair had CPU throttling. The smaller opt-in gain in [[EXP-H7-FINE-BARRIER-L3]] does not repeat across builds in this session. Report wall-neutral for the default flip, not a new speedup.

Integrate under [[POL-INTEGRATION]] for the bitwise kernel check, tested local gain and negligible matched wall delta. `opt/int13` is merge commit `3b5f1654`; its Git tree equals the tested candidate's tree (`6aeea25ecf95c437a79e6cb81cce2ea662b3ee6d`). No release tag. Full transfer of this head is not yet claimed; the earlier TRPV5 result belongs to `opt/int12`.
