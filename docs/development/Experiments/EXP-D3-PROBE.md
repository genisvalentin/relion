---
type: "experiment"
id: "EXP-D3-PROBE"
title: "D3 live probe: deepen vs advance vs repeat at it05 (beta-gal, gate-on head)"
issues: ["[[D3]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "regression"
provenance: "measured"
source_shas: ["28fc1f87ccad986f9b32f00dc10721964af2a73b"]
harness_shas: []
artifact_paths: ["runs/D3/build", "runs/D3/probe-bg-1"]
---

# D3 live probe: deepen vs advance vs repeat at it05 (beta-gal, gate-on head)

**Issues:** [[D3]]

## Plan (predeclared before any run)

As predeclared in [[D3]] "Live probe" (`28fc1f87`, `builds/D3`).

## Run receipts

`runs/D3/probe-bg-1/{deepen5,advance5}` (run, inventory, pp); repeat arm `runs/D2/s3-bg-1/default`.

## Comparison and conclusion

**Per-update reading (masked 0.5 crossing of the iteration half-maps):**
- **Deepen:** the deepened it05 reaches **4.76 Å** (repeat: 7.61 Å; first order-3 update: 4.73 Å). It costs 8.6 s versus 4.9 s for a repeat.
- **The existing map already holds the finer-pose signal**, so D3's premise is confirmed.
- **The gain does not persist:** it06 searches at native depth on the unchanged grid and falls back to 7.57 Å. The gates do not advance earlier, and the schedule is identical to repeat. Net: **+2.2% wall**, no update saved.
- **Advance** (grid stepped down for it05): the same order-3-level signal, cheaper (5.9 s) and persistent. 18 → 17 updates, **−9.2%**, strict pass.
- **Conclusion:** with the native schedule, a one-cycle deeper search is a costlier, non-persistent form of advancing the grid. Per the predeclared stop rule, **D3 stops on beta-gal**; the decision belongs to the grid-advance gate ([[D2]]).
- **Open:** advance5 still gains 9% on top of the slice-3 head, so the pose condition holds the BG order-2 phase about two updates too long. Its threshold cannot be loosened without reaching the HA region where slice 2 lost quality ([[EXP-D2-S2]]), so no single δ serves both datasets. A dataset-independent signal is left to [[D0]].

Pending.

<!-- relopt:begin runs -->
| Arm | Updates | Orders | Wall (s) | masked 0.143 (Å) | masked 0.5 (Å) | mean FSC 60–120 | Δ0.143 | Δ0.5 | Δmean | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|
| repeat (head, `runs/D2/s3-bg-1/default`) | 18 | 222222333445566777 | 166.7 | 3.008 | 3.484 | 0.5026 | — | — | — | — | — |
| deepen5 | 18 | 222222333445566777 | 170.3 | 3.009 | 3.486 | 0.5022 | +0.0011 | +0.0020 | -0.0004 | PASS | PASS |
| advance5 | 17 | 22223334445566777 | 151.4 | 3.002 | 3.484 | 0.5019 | -0.0065 | +0.0002 | -0.0007 | PASS | PASS |
<!-- relopt:end runs -->

