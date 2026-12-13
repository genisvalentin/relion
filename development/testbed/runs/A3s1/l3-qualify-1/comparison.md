Fixture `FIX-BG-L3`; control **head**, candidate **a3s1**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 168.7 | 166.8 | -1.13% | 21/21 | -1.55% (21 it) | -0.0010 / +0.0004 | PASS | PASS |
| 2 | a3s1 | 166.9 | 166.2 | -0.42% | 21/21 | -0.76% (21 it) | -0.0000 / -0.0002 | PASS | PASS |
| 3 | head | 166.6 | 165.6 | -0.60% | 21/21 | -1.05% (21 it) | +0.0002 / -0.0002 | PASS | PASS |

- **Wall:** n = 3, median -0.60%, range -1.13% to -0.42%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0010 Å, max |Δ0.5| 0.0004 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
