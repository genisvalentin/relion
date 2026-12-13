Fixture `FIX-BG-L3`; control **off**, candidate **on**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | off | 239.1 | 234.2 | -2.05% | 21/21 | -2.58% (21 it) | +0.0004 / +0.0003 | PASS | PASS |
| 2 | on | 243.7 | 234.5 | -3.78% | 21/21 | -4.62% (21 it) | +0.0005 / -0.0001 | PASS | PASS |
| 3 | off | 246.6 | 233.6 | -5.27% | 21/21 | -6.06% (21 it) | +0.0002 / +0.0004 | PASS | PASS |

- **Wall:** n = 3, median -3.78%, range -5.27% to -2.05%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0005 Å, max |Δ0.5| 0.0004 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
