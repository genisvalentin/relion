Fixture `FIX-BG-L3`; control **head**, candidate **o3**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 224.8 | 176.4 | -21.53% | 21/21 | -24.43% (21 it) | -0.0008 / -0.0003 | PASS | PASS |
| 2 | o3 | 223.4 | 176.4 | -21.04% | 21/21 | -23.99% (21 it) | -0.0014 / +0.0001 | PASS | PASS |

- **Wall:** n = 2, median -21.28%, range -21.53% to -21.04%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0014 Å, max |Δ0.5| 0.0003 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
