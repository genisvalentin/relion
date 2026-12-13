Fixture `FIX-BG-L3`; control **head**, candidate **a3s1**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 167.9 | 165.9 | -1.19% | 21/21 | -1.45% (21 it) | -0.0001 / +0.0004 | PASS | PASS |
| 2 | a3s1 | 167.7 | 166.4 | -0.78% | 21/21 | -0.75% (21 it) | +0.0020 / -0.0001 | PASS | PASS |

- **Wall:** n = 2, median -0.98%, range -1.19% to -0.78%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0020 Å, max |Δ0.5| 0.0004 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
