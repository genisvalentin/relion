---
type: "experiment"
id: "EXP-I55"
title: "I55: opt-in RELION_NATIVE_ARCH (x86-64-v3, fp-contract off) vs -O3 head"
issues: ["[[I55]]"]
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

# I55: opt-in RELION_NATIVE_ARCH (x86-64-v3, fp-contract off) vs -O3 head

**Issues:** [[I55]]

## Plan (predeclared before any run)

Pending.

## Run receipts

Pending.

## Comparison and conclusion

**Gate 1 (build): PASS.** **Gate 2 (L2 parity vs `-O3` head): PASS** on L5/G3/L4/G2. Poses and significant counts are identical and map FSC is 1.0000000, so `-ffp-contract=off` keeps the host arithmetic unchanged.

**Gate 3 (L3 screen, 2 pairs):** −1.71/−1.32% (median −1.51%), matched E-step −2.06/−1.66%, strict quality pass. Small but outside the ~0.4% spread; 3-pair qualification follows.

Pending.

<!-- relopt:begin parity -->
| regime | ang p95 (°) | frac >1° | shift max (Å) | |Δpmax| max | |ΔLL| max | nr-sig ratio min/max | map FSC min | verdict |
|---|---|---|---|---|---|---|---|---|
| L5 | 0.000 | 0.0000 | 0.000 | 4.51e-04 | 0.100 | 1.0000/1.0000 | 1.0000000 | PASS |
| G3 | 0.000 | 0.0000 | 0.000 | 1.21e-04 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |
| L4 | 0.000 | 0.0000 | 0.000 | 1.23e-04 | 0.001 | 1.0000/1.0000 | 1.0000000 | PASS |
| G2 | 0.000 | 0.0000 | 0.000 | 3.20e-05 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |

Thresholds: `fixtures/thresholds_pad1.json` exact_thresholds per regime. Overall: **PASS**
<!-- relopt:end parity -->

<!-- relopt:begin screen -->
Fixture `FIX-BG-L3`; control **head**, candidate **v3**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 175.5 | 172.5 | -1.71% | 21/21 | -2.06% (21 it) | +0.0007 / -0.0004 | PASS | PASS |
| 2 | v3 | 174.6 | 172.3 | -1.32% | 21/21 | -1.66% (21 it) | -0.0018 / -0.0002 | PASS | PASS |

- **Wall:** n = 2, median -1.51%, range -1.71% to -1.32%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0018 Å, max |Δ0.5| 0.0004 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
<!-- relopt:end screen -->

