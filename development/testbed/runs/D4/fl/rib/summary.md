# rib: D4 FL summary (builds/D4M2 50401370; N2 from trunk it003, FL from N2 it018)

Harness rows (d4p3_fork.sh, vs frozen ref; NOTE update count/schedule cover only iterations with maps) are in harness_rows.md.

- Last global update in N2 (`order < 4`): **g = 18** (`run_it018`)
- N2 launcher wall (from it003): **1450.5 s** (prefix it004..it018: 758.5 s; suffix from it018 to final: **691.5 s** by model.star mtimes, 691.4 s by optimiser.star mtimes)
- Earlier native cont suffix wall (from it003, cont): 1423.8 s; Arm F suffix wall (from it003, F): 1311.1 s

| run | fork from | updates (from it01) | last ckpt | schedule | wall from it003 s | vs N2 total | suffix from it018 s | vs N2 suffix(g) | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs N2 Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| trunk | it000 | 28 | run_it028 | 2222222222222233334445566777 | 1740.8 | +20.0% | – | – | 3.789 | 4.792 | 0.5564 | +0.0000 | +0.0000 | +0.0000 | PASS | PASS | +0.0094 | -0.0196 | +0.0001 | PASS | PASS | +0.0044 | -0.0208 | -0.0002 | PASS | FAIL |
| native_cont | trunk:it003 | 28 | run_it028 | 2222222222222233334445566777 | 1423.8 | -1.8% | – | – | 3.782 | 4.814 | 0.5556 | -0.0076 | +0.0216 | -0.0008 | PASS | FAIL | +0.0018 | +0.0020 | -0.0008 | PASS | PASS | -0.0032 | +0.0007 | -0.0010 | PASS | PASS |
| F | trunk:it003 | 17 | run_it017 | 22233333344556677 | 1311.1 | -9.6% | – | – | 3.835 | 5.053 | 0.5272 | +0.0459 | +0.2609 | -0.0293 | FAIL | FAIL | +0.0553 | +0.2413 | -0.0292 | FAIL | FAIL | +0.0503 | +0.2400 | -0.0294 | FAIL | FAIL |
| N2 | trunk:it003 | 28 | run_it028 | 2222222222222233334445566777 | 1450.5 | +0.0% | 691.5 | +0.0% | 3.785 | 4.813 | 0.5566 | -0.0044 | +0.0208 | +0.0002 | PASS | FAIL | +0.0050 | +0.0013 | +0.0002 | PASS | PASS | +0.0000 | +0.0000 | +0.0000 | PASS | PASS |
| FL | N2:it018 | 28 | run_it028 | 2222222222222233334445566777 | 1448.5 (N2[4..18]+FL) | -0.1% | 690.0 | -0.2% | 3.785 | 4.807 | 0.5567 | -0.0048 | +0.0149 | +0.0003 | PASS | PASS | +0.0046 | -0.0047 | +0.0003 | PASS | PASS | -0.0004 | -0.0059 | +0.0001 | PASS | PASS |

trunk /opt/relion-opt-tools/testbed/runs/D4/pass3c/rib/trunk/run: 0.143 3.7893 Å, 0.5 4.7922 Å, meanFSC 0.5564
frozen reference /opt/relion-opt-tools/testbed/runs/EMPIAR-10028/baseline-30k-r1: 0.143 3.7799 Å, 0.5 4.8118 Å, meanFSC 0.5564
