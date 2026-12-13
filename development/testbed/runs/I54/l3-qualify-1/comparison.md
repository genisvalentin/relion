Fixture `FIX-BG-L3`; control **head**, candidate **o3**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 221.9 | 178.6 | -19.51% | 21/21 | -22.32% (21 it) | -0.0000 / +0.0001 | PASS | PASS |
| 2 | o3 | 223.2 | 175.4 | -21.42% | 21/21 | -24.25% (21 it) | +0.0000 / -0.0002 | PASS | PASS |
| 3 | head | 223.9 | 175.7 | -21.53% | 21/21 | -24.44% (21 it) | +0.0012 / -0.0002 | PASS | PASS |

- **Wall:** n = 3, median -21.42%, range -21.53% to -19.51%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0012 Å, max |Δ0.5| 0.0002 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
