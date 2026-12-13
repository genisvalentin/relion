Fixture `FIX-BG-L3`; control **head**, candidate **s2**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 221.4 | 219.6 | -0.81% | 21/21 | -0.97% (21 it) | -0.0020 / +0.0001 | PASS | PASS |
| 2 | s2 | 221.5 | 221.3 | -0.09% | 21/21 | -0.09% (21 it) | +0.0021 / +0.0007 | PASS | PASS |

- **Wall:** n = 2, median -0.45%, range -0.81% to -0.09%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0021 Å, max |Δ0.5| 0.0007 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
