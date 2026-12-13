Fixture `FIX-BG-L3`; control **prev**, candidate **best**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | prev | 165.6 | 165.2 | -0.24% | 21/19 | +0.67% (6 it, split at 7) | -0.0017 / -0.0091 | PASS | FAIL |
| 2 | best | 167.7 | 166.6 | -0.66% | 21/19 | -0.48% (6 it, split at 7) | -0.0019 / -0.0098 | PASS | FAIL |
| 3 | prev | 168.1 | 167.2 | -0.54% | 21/19 | +0.94% (6 it, split at 7) | -0.0018 / -0.0098 | PASS | FAIL |

- **Wall:** n = 3, median -0.54%, range -0.66% to -0.24%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: no; max |Δ0.143| 0.0019 Å, max |Δ0.5| 0.0098 Å.
- **Schedule:** at least one pair followed different auto-refine trajectories; its wall delta mixes code and schedule effects (see matched E-step column).
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
