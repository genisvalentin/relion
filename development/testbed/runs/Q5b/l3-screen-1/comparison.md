Fixture `FIX-BG-L3`; control **off**, candidate **on**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | off | 236.1 | 235.3 | -0.34% | 21/21 | -0.96% (21 it) | +0.0011 / +0.0003 | PASS | PASS |
| 2 | on | 244.2 | 236.4 | -3.19% | 21/21 | -3.86% (21 it) | -0.0021 / -0.0002 | PASS | PASS |

- **Wall:** n = 2, median -1.77%, range -3.19% to -0.34%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0021 Å, max |Δ0.5| 0.0003 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
