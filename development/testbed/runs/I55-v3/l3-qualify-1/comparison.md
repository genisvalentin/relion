Fixture `FIX-BG-L3`; control **head**, candidate **v3**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 174.9 | 173.1 | -1.03% | 21/21 | -1.10% (21 it) | +0.0005 / +0.0004 | PASS | PASS |
| 2 | v3 | 176.9 | 173.7 | -1.81% | 21/21 | -2.14% (21 it) | +0.0007 / -0.0002 | PASS | PASS |
| 3 | head | 178.7 | 175.3 | -1.90% | 21/21 | -2.15% (21 it) | +0.0001 / +0.0008 | PASS | PASS |

- **Wall:** n = 3, median -1.81%, range -1.90% to -1.03%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0007 Å, max |Δ0.5| 0.0008 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
