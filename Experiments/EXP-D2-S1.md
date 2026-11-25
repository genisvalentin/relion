---
type: "experiment"
id: "EXP-D2-S1"
title: "D2 slice 1: resolution gain vs best-so-far (same binary, off vs on)"
issues: ["[[D2]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "within-spread"
provenance: "measured"
source_shas: ["0ad1ce356f76bdf3df91737d542e7be24d3bec94"]
harness_shas: []
artifact_paths: ["runs/D2/build", "runs/D2/l3-screen-1", "runs/D2/l3-qualify-1"]
paired_n: 3
---

# D2 slice 1: resolution gain vs best-so-far (same binary, off vs on)

**Issues:** [[D2]]

## Plan (predeclared before any run)

As predeclared in [[D2]] "Slice 1" (2026-11-25): same binary `builds/D2` (`wp/D2-bestres` @ `0ad1ce35`, on `opt/int3`), `RELION_RESOL_GAIN_VS_BEST=0` vs `=1`, [[FIX-BG-L3]].

## Run receipts

`runs/D2/build`; `runs/D2/l3-screen-1` (2 pairs); `runs/D2/l3-qualify-1` (3 pairs).

## Comparison and conclusion

**Result, in [[D0]] terms: fewer updates, better map, no wall gain.**
- **Map updates: 21 → 19** in all 5 pairs. Schedule `222222222 33 44 555 66 777` → `2222222 333 44 55 66 777`.
  - The order-2 phase ends at it06 instead of it08: the one-shell FSC oscillation no longer resets the resolution gate.
  - One iteration moves into order 3, which now needs 3 updates instead of 2. Order 5 loses one.
- **Quality:** deterministic and slightly **better**, not equivalent.
  - Every pair: 0.143 crossing −0.002 Å, 0.5 crossing −0.009 to −0.010 Å, mean FSC ≈ +0.0055.
  - Vs pinned: candidate 0.5 crossing −0.011 Å and mean FSC +0.0054; control −0.001 Å and −0.0002.
  - Passes the 0.10 Å acceptance gate. The historical two-sided strict verdict fails because the mean-FSC change exceeds 0.005 *in the improving direction*. Per [[POL-GATES]], this is reported as changed quality, not unchanged.
- **Wall:** screen −1.92/−0.60%; qualification −0.24/−0.66/−0.54%, **median −0.54%**. The two updates saved are cheap global ones, and the extra order-3 update costs about as much as they do.
- **Decision:** not merged; **kept as D0 evidence**. The resolution gate is one of several reasons for repeats (a gap the gate cannot explain remains at order 3 and at the 4.62 Å end plateau). Removing it changes the count, but at these grid costs not the wall. Re-evaluate on [[FIX-HA-50K]] / [[FIX-RIB-30K]] trajectories in the D0 inventory, where global iterations cost a larger share.

Pending.

<!-- relopt:begin screen -->
Fixture `FIX-BG-L3`; control **prev**, candidate **best**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | prev | 166.6 | 163.4 | -1.92% | 21/19 | -1.75% (6 it, split at 7) | -0.0024 / -0.0096 | PASS | FAIL |
| 2 | best | 166.4 | 165.4 | -0.60% | 21/19 | +0.00% (6 it, split at 7) | -0.0019 / -0.0095 | PASS | FAIL |

- **Wall:** n = 2, median -1.26%, range -1.92% to -0.60%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: no; max |Δ0.143| 0.0024 Å, max |Δ0.5| 0.0096 Å.
- **Schedule:** at least one pair followed different auto-refine trajectories; its wall delta mixes code and schedule effects (see matched E-step column).
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
<!-- relopt:end screen -->

<!-- relopt:begin qualify -->
Fixture `FIX-BG-L3`; control **prev**, candidate **best**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | prev | 165.6 | 165.2 | -0.24% | 21/19 | +0.67% (6 it, split at 7) | -0.0017 / -0.0091 | PASS | FAIL |
| 2 | best | 167.7 | 166.6 | -0.66% | 21/19 | -0.48% (6 it, split at 7) | -0.0019 / -0.0098 | PASS | FAIL |
| 3 | prev | 168.1 | 167.2 | -0.54% | 21/19 | +0.94% (6 it, split at 7) | -0.0018 / -0.0098 | PASS | FAIL |

- **Wall:** n = 3, median -0.54%, range -0.66% to -0.24%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: no; max |Δ0.143| 0.0019 Å, max |Δ0.5| 0.0098 Å.
- **Schedule:** at least one pair followed different auto-refine trajectories; its wall delta mixes code and schedule effects (see matched E-step column).
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
<!-- relopt:end qualify -->

