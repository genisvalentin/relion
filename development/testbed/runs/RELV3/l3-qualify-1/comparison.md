Fixture `FIX-BG-L3`; control **v2**, candidate **v3**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | v2 | 233.9 | 184.2 | -21.25% | 21/21 | -23.97% (21 it) | -0.0000 / -0.0000 | PASS | PASS |
| 2 | v3 | 233.4 | 187.5 | -19.67% | 21/21 | -22.36% (21 it) | +0.0016 / -0.0001 | PASS | PASS |
| 3 | v2 | 232.4 | 186.8 | -19.62% | 21/21 | -22.24% (21 it) | -0.0030 / -0.0002 | PASS | PASS |

- **Wall:** n = 3, median -19.67%, range -21.25% to -19.62%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0030 Å, max |Δ0.5| 0.0002 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
