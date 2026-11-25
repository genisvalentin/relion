---
type: "experiment"
id: "EXP-D2-S2"
title: "D2 slice 2: global-phase FSC0.5 signal gate (beta-gal, beta-gal+ini30, HA-50K)"
issues: ["[[D2]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "fail"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["6bf1de39f56b08be59aa5a8ad358598b5721ab7e"]
harness_shas: []
artifact_paths: ["runs/D2/s2-bg-1", "runs/D2/s2-ha-1"]
---

# D2 slice 2: global-phase FSC0.5 signal gate (beta-gal, beta-gal+ini30, HA-50K)

**Issues:** [[D2]]

## Plan (predeclared before any run)

As predeclared in [[D2]] "Slice 2" (`6bf1de39`, ε = 0.02). One diagnostic run per arm; references are the head trajectories [[EXP-D0-INV-BG]] and [[EXP-D0-INV-HA]]. The BG + ini30 arm is compared with the ini 50 reference, so it measures the combined change.

## Run receipts

`runs/D2/s2-bg-1/{gate,gate-ini30}`, `runs/D2/s2-ha-1/gate` (each: `run.log` with the gate decision lines, `inventory/`, `run/pp`).

## Comparison and conclusion

> **Count correction (2026-11-25):** reference update counts were first hand-typed including it00 (BG 21, HA 17). Counted from it01, as for every arm, they are **BG 20, HA 16**; figures below are corrected.

**Reading.**
- **The gate fired as predeclared on all three runs.**
  - BG: order 2 = it01–05; order 3 also gated after 2 updates.
  - BG + ini30: order 2 = it01–04.
  - HA: order 2 unchanged; order 3 cut after it09.
- **Beta-gal:**
  - Gate: 20 → 17 updates, **−9.7%** wall, strict pass.
  - Gate + `--ini_high 30`: 20 → 15 updates, **−21.5%** wall, strict pass.
- **HA-50K:** 16 → 14 updates, **−21.9%** wall, but the final map **fails** (0.143 crossing 4.93 vs 4.79 Å, +0.11 Å; 0.5 crossing +0.05 Å).
  - The trajectories are identical to it09, so the loss comes from the two skipped order-3 updates and the shorter local phase that follows.
  - Per-update masked 0.143 on HA iteration maps swings between 4.87 and 5.28 Å, and only one head reference exists. **HA's run-to-run spread is unknown**, so a head repeat (`runs/D0/ha-head-repeat`) decides whether +0.11 Å is real.
- **Interpretation, if the failure holds:** on HA, the order-3 updates the 0.5-crossing signal calls "flat" still carry information that the native pose-change gate sees (angle changes falling more than 3% per update). The 0.5 crossing is too coarse a signal for a low-resolution, noisy target. The gate would then need either a second condition (the pose-change rate also flat) or a signal closer to the acceptance metric.

Pending.

<!-- relopt:begin runs -->
| Arm | Updates | Orders | Wall (s) | masked 0.143 (Å) | masked 0.5 (Å) | mean FSC 60–120 | Δ0.143 | Δ0.5 | Δmean | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|
| BG reference (`runs/D0/traj-bg-head-1`) | 20 | 22222222334455566777 | 167.4 | 3.010 | 3.494 | 0.4972 | — | — | — | — | — |
| BG gate | 17 | 22222334445566777 | 151.2 | 3.005 | 3.482 | 0.5017 | -0.0050 | -0.0120 | +0.0044 | PASS | PASS |
| BG gate + ini30 | 15 | 222233445566777 | 131.4 | 3.016 | 3.489 | 0.5001 | +0.0058 | -0.0050 | +0.0029 | PASS | PASS |
| HA reference (`runs/D0/traj-ha50k-head-1`) | 16 | 2222223333344555 | 1816.3 | 4.791 | — | — | — | — | — | — | — |
| HA gate | 14 | 22222233344555 | 1417.9 | 4.884 | 6.308 | 0.0538 | +0.1116 | +0.0527 | -0.0064 | FAIL | FAIL |
<!-- relopt:end runs -->

