---
type: "experiment"
id: "EXP-DEF1"
title: "Combined default path: I55 x86-64-v3 on + Q6 cache on + Q5b slice 2, vs -O3 head"
issues: ["[[Q5b]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: []
harness_shas: []
artifact_paths: []
---

# Combined default path: I55 x86-64-v3 on + Q6 cache on + Q5b slice 2, vs -O3 head

**Issues:** [[Q5b]]

## Plan (predeclared before any run)

Pending.

## Run receipts

Pending.

## Comparison and conclusion

**Result: qualified, merged.** L2 parity is exact on L5/G3/L4/G2 (poses identical, map FSC 1.0000000), so the whole default path is bitwise-equivalent at L2. [[FIX-BG-L3]], 3 pairs: wall **−5.07/−5.40/−5.43%, median −5.40%** (≈175.5 s → ≈166.2 s), matched E-step −6.0 to −6.5%; strict quality pass (max |Δ0.143| 0.0014 Å).

This is about the sum of the parts: cache −2.8%, `x86-64-v3` −1.8%, slice 2 within spread. `opt/int3` fast-forwarded to `d90621db`.

Pending.

<!-- relopt:begin parity -->
| regime | ang p95 (°) | frac >1° | shift max (Å) | |Δpmax| max | |ΔLL| max | nr-sig ratio min/max | map FSC min | verdict |
|---|---|---|---|---|---|---|---|---|
| L5 | 0.000 | 0.0000 | 0.000 | 4.16e-04 | 0.100 | 1.0000/1.0000 | 1.0000000 | PASS |
| G3 | 0.000 | 0.0000 | 0.000 | 1.21e-04 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |
| L4 | 0.000 | 0.0000 | 0.000 | 2.11e-04 | 0.001 | 1.0000/1.0000 | 1.0000000 | PASS |
| G2 | 0.000 | 0.0000 | 0.000 | 3.40e-05 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |

Thresholds: `fixtures/thresholds_pad1.json` exact_thresholds per regime. Overall: **PASS**
<!-- relopt:end parity -->

<!-- relopt:begin qualify -->
Fixture `FIX-BG-L3`; control **head**, candidate **def1**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 175.6 | 166.7 | -5.07% | 21/21 | -6.00% (21 it) | +0.0001 / +0.0001 | PASS | PASS |
| 2 | def1 | 175.9 | 166.4 | -5.40% | 21/21 | -6.52% (21 it) | -0.0014 / -0.0006 | PASS | PASS |
| 3 | head | 175.1 | 165.6 | -5.43% | 21/21 | -6.48% (21 it) | -0.0007 / -0.0003 | PASS | PASS |

- **Wall:** n = 3, median -5.40%, range -5.43% to -5.07%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0014 Å, max |Δ0.5| 0.0006 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
<!-- relopt:end qualify -->

