Fixture `FIX-BG-L3`; control **prev**, candidate **best**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | prev | 166.6 | 163.4 | -1.92% | 21/19 | -1.75% (6 it, split at 7) | -0.0024 / -0.0096 | PASS | FAIL |
| 2 | best | 166.4 | 165.4 | -0.60% | 21/19 | +0.00% (6 it, split at 7) | -0.0019 / -0.0095 | PASS | FAIL |

- **Wall:** n = 2, median -1.26%, range -1.92% to -0.60%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: no; max |Δ0.143| 0.0024 Å, max |Δ0.5| 0.0096 Å.
- **Schedule:** at least one pair followed different auto-refine trajectories; its wall delta mixes code and schedule effects (see matched E-step column).
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
