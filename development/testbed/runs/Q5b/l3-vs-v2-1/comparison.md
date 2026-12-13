Fixture `FIX-BG-L3`; control **v2**, candidate **q5b**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | v2 | 239.8 | 232.0 | -3.25% | 21/21 | -2.42% (21 it) | -0.0031 / -0.0011 | PASS | PASS |
| 2 | q5b | 233.9 | 224.9 | -3.85% | 21/21 | -4.34% (21 it) | +0.0017 / +0.0000 | PASS | PASS |
| 3 | v2 | 233.5 | 225.7 | -3.34% | 21/21 | -4.12% (21 it) | +0.0001 / +0.0003 | PASS | PASS |

- **Wall:** n = 3, median -3.34%, range -3.85% to -3.25%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0031 Å, max |Δ0.5| 0.0011 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
