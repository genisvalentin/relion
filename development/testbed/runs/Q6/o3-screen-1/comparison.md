Fixture `FIX-BG-L3`; control **off**, candidate **cache**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | off | 178.0 | 171.2 | -3.82% | 21/21 | -4.78% (21 it) | -0.0010 / -0.0001 | PASS | PASS |
| 2 | cache | 176.9 | 173.9 | -1.70% | 21/21 | -4.14% (21 it) | -0.0012 / +0.0003 | PASS | PASS |

- **Wall:** n = 2, median -2.76%, range -3.82% to -1.70%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0012 Å, max |Δ0.5| 0.0003 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
