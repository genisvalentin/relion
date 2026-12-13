Fixture `FIX-BG-L3`; control **v10**, candidate **v11-default**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | v10 | 66.2 | 66.1 | -0.15% | 21/21 | — | +0.0001 / -0.0002 | PASS | PASS |
| 2 | v11-default | 66.4 | 66.0 | -0.60% | 21/21 | — | +0.0011 / +0.0014 | PASS | PASS |
| 3 | v10 | 66.6 | 66.5 | -0.15% | 21/21 | — | +0.0016 / -0.0003 | PASS | PASS |

- **Wall:** n = 3, median -0.15%, range -0.60% to -0.15%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0016 Å, max |Δ0.5| 0.0014 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
