# rib: D4 M2/MG2 summary (builds/D4M2 50401370; forks from trunk it003)

Harness rows (d4p3_fork.sh, vs frozen ref; NOTE its update count/schedule cover only iterations with maps, i.e. from it003) are in harness_rows.md.

Native suffix wall (mean of cont) = 1423.8 s; Arm F suffix wall (mean of F) = 1311.1 s

| run | updates (from it01) | last ckpt | schedule | suffix wall s | vs native cont | vs F | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| trunk | 28 | run_it028 | 2222222222222233334445566777 | 1740.8 | +22.3% | +32.8% | 3.789 | 4.792 | 0.5564 | +0.0000 | +0.0000 | +0.0000 | PASS | PASS | +0.0094 | -0.0196 | +0.0001 | PASS | PASS |
| cont | 28 | run_it028 | 2222222222222233334445566777 | 1423.8 | +0.0% | +8.6% | 3.782 | 4.814 | 0.5556 | -0.0076 | +0.0216 | -0.0008 | PASS | FAIL | +0.0018 | +0.0020 | -0.0008 | PASS | PASS |
| F | 17 | run_it017 | 22233333344556677 | 1311.1 | -7.9% | +0.0% | 3.835 | 5.053 | 0.5272 | +0.0459 | +0.2609 | -0.0293 | FAIL | FAIL | +0.0553 | +0.2413 | -0.0292 | FAIL | FAIL |
| M2 | 17 | run_it017 | 22233333344556677 | 1290.2 | -9.4% | -1.6% | 3.836 | 5.051 | 0.5283 | +0.0471 | +0.2591 | -0.0282 | FAIL | FAIL | +0.0565 | +0.2395 | -0.0281 | FAIL | FAIL |
| MG2 | 17 | run_it017 | 22233333344556677 | 1139.2 | -20.0% | -13.1% | 3.835 | 5.046 | 0.5287 | +0.0459 | +0.2535 | -0.0278 | FAIL | FAIL | +0.0553 | +0.2340 | -0.0277 | FAIL | FAIL |

frozen reference /opt/relion-opt-tools/testbed/runs/EMPIAR-10028/baseline-30k-r1: 0.143 3.7799 Å, 0.5 4.8118 Å, meanFSC 0.5564
