---
type: "experiment"
id: "EXP-D2-S3"
title: "D2 slice 3: signal gate + pose condition (delta 0.15), beta-gal and HA-50K"
issues: ["[[D2]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["5677fddf883b0bbe964776ff29ce819a97645dbe"]
harness_shas: []
artifact_paths: ["runs/D2/s3-bg-1", "runs/D2/s3-ha-1", "runs/D0/ha-head-repeat"]
---

# D2 slice 3: signal gate + pose condition (delta 0.15), beta-gal and HA-50K

**Issues:** [[D2]]

## Plan (predeclared before any run)

As predeclared in [[D2]] "Slice 3" (`5677fddf`; `RELION_D2_SIGNAL_GATE=1`, `RELION_D2_POSE_DELTA=0.15`). One run each on BG and HA vs the head references; HA acceptance within the measured head spread.

## Run receipts

`runs/D2/s3-bg-1/gate-pose`, `runs/D2/s3-ha-1/gate-pose`, HA spread `runs/D0/ha-head-repeat/head2`.

## Comparison and conclusion

> **Count correction (2026-11-25):** reference update counts were first hand-typed including it00 (BG 21, HA 17). Counted from it01, as for every arm, they are **BG 20, HA 16**; figures below are corrected.

**Reading.**
- **The gate fired where predeclared on both datasets** (BG order 2 = it01–06; HA order 3 = it07–10). The next order then took one extra update on each.
- **BG:** 20 → 18 updates, wall **−0.9%** (neutral). Map slightly better; strict fails only on mean FSC +0.0054 in the improving direction.
- **HA:** 16 → 16 updates (no update saved: one expensive order-3 update is replaced by a cheap order-4 one; orders 6/5/2/3 → 6/4/3/3), wall **−9.8%** vs the reference (−8.5% vs the head repeat). Δ0.143 −0.02 Å, Δ0.5 +0.002 Å, Δmean +0.005. Within the measured spread: **pass**.
- The pose condition removes slice 2's HA loss (+0.11 Å). It also gives up slice 2's BG gain: the pose statistic is still falling at BG it05.
- **Policy:** neutral on beta-gal and a gain on a second dataset, so this is a default-on candidate under [[POL-INTEGRATION]]. It needed a repeat on beta-gal ([[POL-GATES]] run budget); a second HA run is not planned (HA rule).
- **Repeat and default build:** BG `gate-pose-r2` and BG `default` (`58cb931f`, gate on by default) reproduce the schedule `222222333445566777` (18 updates) and the quality (Δ0.143 −0.002, Δ0.5 −0.010, Δmean +0.0054), with walls 164.8 and 166.7 s. Three-run BG median: 165.9 s (−0.9%). **Merged into `opt/int3` (`c3533cb3`), default on**; `RELION_D2_SIGNAL_GATE=0` restores the native schedule.

Pending.

<!-- relopt:begin runs -->
| Arm | Updates | Orders | Wall (s) | masked 0.143 (Å) | masked 0.5 (Å) | mean FSC 60–120 | Δ0.143 | Δ0.5 | Δmean | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|
| BG reference | 20 | 22222222334455566777 | 167.4 | 3.010 | 3.494 | 0.4972 | — | — | — | — | — |
| BG gate-pose | 18 | 222222333445566777 | 165.9 | 3.007 | 3.484 | 0.5027 | -0.0036 | -0.0098 | +0.0054 | PASS | FAIL |
| HA reference | 16 | 2222223333344555 | 1816.3 | 4.772 | 6.255 | 0.0602 | — | — | — | — | — |
| HA head repeat (spread) | 16 | 2222223333344555 | 1790.8 | 4.752 | 6.285 | 0.0588 | -0.0206 | +0.0298 | -0.0014 | PASS | FAIL |
| HA gate-pose | 16 | 2222223333444555 | 1637.7 | 4.752 | 6.257 | 0.0652 | -0.0208 | +0.0022 | +0.0050 | PASS | FAIL |
<!-- relopt:end runs -->

