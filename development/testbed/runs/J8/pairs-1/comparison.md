Fixture `FIX-BG-L3`; control **j4**, candidate **j8**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | j4 | 234.9 | 235.8 | +0.38% | 21/21 | +1.05% (21 it) | +0.0003 / -0.0002 | PASS | PASS |
| 2 | j8 | 234.1 | 236.0 | +0.81% | 21/21 | +1.05% (21 it) | +0.0021 / +0.0002 | PASS | PASS |
| 3 | j4 | 234.2 | 236.5 | +0.98% | 21/21 | +1.11% (21 it) | -0.0014 / +0.0003 | PASS | PASS |

- **Wall:** n = 3, median +0.81%, range +0.38% to +0.98%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0021 Å, max |Δ0.5| 0.0003 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
