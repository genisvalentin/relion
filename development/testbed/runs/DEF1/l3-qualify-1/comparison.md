Fixture `FIX-BG-L3`; control **head**, candidate **def1**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 175.6 | 166.7 | -5.07% | 21/21 | -6.00% (21 it) | +0.0001 / +0.0001 | PASS | PASS |
| 2 | def1 | 175.9 | 166.4 | -5.40% | 21/21 | -6.52% (21 it) | -0.0014 / -0.0006 | PASS | PASS |
| 3 | head | 175.1 | 165.6 | -5.43% | 21/21 | -6.48% (21 it) | -0.0007 / -0.0003 | PASS | PASS |

- **Wall:** n = 3, median -5.40%, range -5.43% to -5.07%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0014 Å, max |Δ0.5| 0.0006 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
