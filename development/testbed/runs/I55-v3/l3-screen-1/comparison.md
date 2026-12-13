Fixture `FIX-BG-L3`; control **head**, candidate **v3**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 175.5 | 172.5 | -1.71% | 21/21 | -2.06% (21 it) | +0.0007 / -0.0004 | PASS | PASS |
| 2 | v3 | 174.6 | 172.3 | -1.32% | 21/21 | -1.66% (21 it) | -0.0018 / -0.0002 | PASS | PASS |

- **Wall:** n = 2, median -1.51%, range -1.71% to -1.32%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0018 Å, max |Δ0.5| 0.0004 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
