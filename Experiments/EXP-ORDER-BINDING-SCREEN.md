---
type: "experiment"
id: "EXP-ORDER-BINDING-SCREEN"
title: "Saved BG/RIB trajectories: order-2 gate binding and maximum local order"
issues: ["[[D6]]", "[[H5]]"]
kind: "diagnostic"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["7787d5a71bb821da098557fb532636a06c1f1bbe", "442e4d98002a4cae99227d09f1384d97649fd267"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/screen-d6-h5.py", "runs/BacklogReview-20261206/d6-h5-screen.txt", "runs/A2k/qual/l3/kc-r1/run.log", "runs/A2k/qual/rib/kc/run.log", "runs/H12/h14ph/ph8/run.log"]
---

# Saved BG/RIB trajectories: order-2 gate binding and maximum local order

No new refinement run. The script joins the logged counters before each expectation to the coarse order from that iteration's sampling STAR. In the native schedule each vote needs a no-gain counter of at least one (`src/ml_optimiser.cpp:10118,10179`; `src/ml_optimiser.h:92–93`). The initial iteration and the first order-3 iteration are not repeat decisions. The last column excludes the joined all-data iteration.

| Run | Order-2 expectations | Same-order decisions | Resolution only | Hidden variables only | Both | Maximum non-final local coarse order |
|---|---:|---:|---:|---:|---:|---:|
| BG historical A2k | 8 | 7 | 2 | 2 | 3 | 7 |
| RIB historical A2k | 14 | 13 | 1 | 4 | 8 | 7 |
| BG `opt/int11` | 8 | 7 | 2 | 2 | 3 | 7 |

**D6:** Removing only the resolution veto, with the observed votes held fixed, would change at most two BG decisions and one RIB decision. The hidden-variable veto is present in 5/7 and 12/13 decisions respectively. This is the predeclared stop condition for the proposed block-EM prototype: the hypothesised resolution-only mechanism is not the main blocker. A different reference trajectory could change both votes; this diagnostic is not a bound on that untested algorithm's final speed or quality.

**H5:** No non-final local update in these runs reaches coarse order 8, the stated deployment threshold. This rules out savings on the measured path, not on the reported order-8+ workload. It does not test hierarchical cull parity or scalability.
