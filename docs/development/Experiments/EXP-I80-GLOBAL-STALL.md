---
type: "experiment"
id: "EXP-I80-GLOBAL-STALL"
title: "I80: user-reported v11 global-search plateau and counter replay"
issues: ["[[I80]]"]
kind: "diagnostic"
test_layer: null
fixture_id: null
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-scored; user log ends in expectation 15"
performance_verdict: "not-scored; expectation progress totals only, no matched treatment"
provenance: "user-supplied log excerpt and offline counter replay; no binary hash or job inputs"
artifact_paths: []
---

# Global-search plateau in user-reported v11 run

## Provenance and scope

Transcribed from the inline log attached to the user's report. The original attachment path is not mounted in the testbed. Banner: `5.1.1-relion-opt-v11`, base double / CUDA single; one leader plus four GPU followers, six threads per rank; nine optics groups; 350 Å particle diameter. No exact binary hash, STARs, complete command, environment, final map or final runtime supplied. Source references are to inspected v11 tag `3701edcc`, not a proven binary identity. First block: 15° coarse / 7.5° fine (`oversampling=1`), global through expectation 9; second block: 7.5° coarse / 3.75° fine, first used at expectation 10 and still global in the last visible decision. Exact configured local-entry threshold is unknown.

## Selected printed values

`Resolution`, angle/offset changes and their counters are logged at the **start** of the numbered expectation, using the preceding update. `Fine step` and the progress time belong to the expectation **about to run**. The time column is the completed expectation progress total, not enclosing iteration or launcher wall. Iteration 15 has elapsed/estimated time only and is excluded from totals.

| Expectation | Fine step (°) | Working resolution (Å) | Resolution no-gain | Mean angular change (°) | RMS offset change (Å) | Hidden-var no-gain | Completed expectation (min) |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 7.5 | 58.1091 | 0 | 999 | 999 | 0 | 13.48 |
| 2 | 7.5 | 58.1091 | 1 | 81.8993 | 3.64852 | 0 | 16.75 |
| 3 | 7.5 | 7.43256 | 0 | 35.986 | 3.30852 | 0 | 17.65 |
| 4 | 7.5 | 7.70121 | 1 | 23.9929 | 3.13895 | 0 | 16.60 |
| 5 | 7.5 | 6.03019 | 0 | 15.4809 | 2.43313 | 0 | 17.55 |
| 6 | 7.5 | 5.55826 | 0 | 14.8386 | 2.08584 | 0 | 18.03 |
| 7 | 7.5 | 5.41695 | 0 | 14.0968 | 1.93703 | 0 | 18.22 |
| 8 | 7.5 | 5.37143 | 0 | 13.1868 | 1.81288 | 0 | 18.20 |
| 9 | 7.5 | 5.37143 | 1 | 12.3292 | 1.76587 | 0 | 18.18 |
| 10 | 3.75 | 5.37143 | 2 | 12.6113 | 1.77316 | 1 | 25.90 |
| 11 | 3.75 | 4.09744 | 0 | 8.72471 | 1.22888 | 0 | 23.35 |
| 12 | 3.75 | 3.94568 | 0 | 11.2286 | 1.06672 | 0 | 23.55 |
| 13 | 3.75 | 3.92147 | 0 | 9.31047 | 0.988356 | 0 | 23.58 |
| 14 | 3.75 | 3.94568 | 1 | 8.86478 | 0.957672 | 0 | 23.45 |
| 15 | 3.75 | 3.92147 | 0 | 8.79395 | 0.957717 | 1 | incomplete |

## Offline check and limits

- Complete expectation totals: iterations 1–9 **154.66 min**; iterations 10–14 **119.83 min** (median **23.55 min**); iterations 12–14 **70.58 min observed**, not a savings estimate. Neither scratch staging nor later work is included. The interesting case is late in the second block, not its entire duration: there is real progress from 5.37143 to 4.09744 and then 3.94568 Å in the printed working statistic.
- Applying v11's reciprocal-resolution comparison with `0.0001 Å⁻¹` and resetting the count at the observed step-down reproduces the printed resolution counters on iterations 1–15. At iteration 15, the rebound from 3.94568 to 3.92147 Å is +0.001565 Å⁻¹ versus previous, but **zero** versus best. The previous-value counter therefore resets; the existing best-value comparator would instead read **2**, with the logged hidden-variable counter at **1**. This clears the two counter predicates on this shadow decision only; it is not a live intervention or authorization to enter local search.
- At iteration 14, the resolution counter already qualifies, but the offset change fell just far enough to keep the hidden-variable counter at zero: `1.03 × 0.957672 = 0.98640216 < 0.988356 Å` (prior minimum at this order) and `0.957672 > 0.4 × 0.512159 Å` (the fine shift-step test). By iteration 15 angles and shifts were relatively flat versus iteration 14. This is a reason to check both vetoes, not proof all pose populations have stabilized.
- No final quality comparison or realized savings. The displayed trajectory cannot prove that the 0.02421 Å rebound is pure noise; repeating analysis on saved half-model curves and native controls is part of [[I80]]. The completed state here describes the **log diagnosis**, not the incomplete refinement.
