# D4 M2/MG2 Campaign Summary (all specimens)

# bg: D4 M2/MG2 summary (builds/D4M2 50401370; forks from trunk it003)

Harness rows (d4p3_fork.sh, vs frozen ref; NOTE its update count/schedule cover only iterations with maps, i.e. from it003) are in harness_rows.md.

Native suffix wall (mean of cnf-1, cnf-2) = 130.3 s; Arm F suffix wall (mean of F, F-2) = 95.1 s

| run | updates (from it01) | last ckpt | schedule | suffix wall s | vs native cont | vs F | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| trunk | 20 | run_it020 | 22222222334455566777 | 130.0 | -0.3% | +36.7% | 3.010 | 3.493 | 0.4973 | +0.0000 | +0.0000 | +0.0000 | PASS | PASS | +0.0007 | -0.0003 | +0.0002 | PASS | PASS |
| cnf-1 | 20 | run_it020 | 22222222334455566777 | 130.1 | -0.2% | +36.8% | 3.010 | 3.494 | 0.4973 | -0.0003 | +0.0005 | +0.0001 | PASS | PASS | +0.0004 | +0.0002 | +0.0003 | PASS | PASS |
| cnf-2 | 20 | run_it020 | 22222222334455566777 | 130.6 | +0.2% | +37.3% | 3.010 | 3.494 | 0.4973 | -0.0003 | +0.0005 | +0.0001 | PASS | PASS | +0.0003 | +0.0003 | +0.0003 | PASS | PASS |
| F | 14 | run_it014 | 22233444556677 | 92.6 | -29.0% | -2.6% | 3.019 | 3.489 | 0.5004 | +0.0086 | -0.0049 | +0.0032 | PASS | PASS | +0.0092 | -0.0051 | +0.0034 | PASS | PASS |
| F-2 | 14 | run_it014 | 22233444556677 | 97.6 | -25.1% | +2.6% | 3.017 | 3.488 | 0.5006 | +0.0063 | -0.0049 | +0.0033 | PASS | PASS | +0.0070 | -0.0052 | +0.0035 | PASS | PASS |
| M2 | 14 | run_it014 | 22233444556677 | 94.6 | -27.4% | -0.5% | 3.018 | 3.487 | 0.5005 | +0.0075 | -0.0062 | +0.0033 | PASS | PASS | +0.0081 | -0.0065 | +0.0035 | PASS | PASS |
| MG2 | 14 | run_it014 | 22233444556677 | 93.4 | -28.3% | -1.8% | 3.018 | 3.487 | 0.5005 | +0.0074 | -0.0062 | +0.0033 | PASS | PASS | +0.0081 | -0.0064 | +0.0035 | PASS | PASS |
| M2-2 | 14 | run_it014 | 22233444556677 | 94.0 | -27.9% | -1.2% | 3.018 | 3.487 | 0.5005 | +0.0076 | -0.0059 | +0.0033 | PASS | PASS | +0.0083 | -0.0062 | +0.0035 | PASS | PASS |
| MG2-2 | 14 | run_it014 | 22233444556677 | 94.1 | -27.8% | -1.1% | 3.018 | 3.487 | 0.5005 | +0.0075 | -0.0061 | +0.0032 | PASS | PASS | +0.0082 | -0.0063 | +0.0034 | PASS | PASS |

frozen reference /opt/relion-opt-tools/testbed/runs/INT3/verify-default-1/default/run: 0.143 3.0098 Å, 0.5 3.4937 Å, meanFSC 0.4970

# ha: D4 M2/MG2 summary (builds/D4M2 50401370; forks from trunk it003)

Harness rows (d4p3_fork.sh, vs frozen ref; NOTE its update count/schedule cover only iterations with maps, i.e. from it003) are in harness_rows.md.

Native suffix wall (mean of cont) = 1235.4 s; Arm F suffix wall (mean of F) = 835.8 s

| run | updates (from it01) | last ckpt | schedule | suffix wall s | vs native cont | vs F | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | 0.5 in 6.22–6.29 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| trunk | 16 | run_it016 | 2222223333344555 | 1215.7 | -1.6% | +45.5% | 4.767 | 6.246 | 0.0631 | +0.0000 | +0.0000 | +0.0000 | PASS | PASS | +0.0086 | +0.0231 | +0.0027 | PASS | FAIL | yes |
| cont | 16 | run_it016 | 2222223333344555 | 1235.4 | +0.0% | +47.8% | 4.773 | 6.255 | 0.0620 | +0.0053 | +0.0097 | -0.0011 | PASS | PASS | +0.0139 | +0.0328 | +0.0016 | PASS | FAIL | yes |
| F | 10 | run_it010 | 2223334455 | 835.8 | -32.3% | +0.0% | 4.775 | 6.434 | 0.0592 | +0.0074 | +0.1881 | -0.0038 | FAIL | FAIL | +0.0160 | +0.2112 | -0.0011 | FAIL | FAIL | no |
| M2 | 11 | run_it011 | 22233344555 | 905.2 | -26.7% | +8.3% | 4.730 | 6.406 | 0.0554 | -0.0375 | +0.1606 | -0.0076 | FAIL | FAIL | -0.0288 | +0.1837 | -0.0049 | FAIL | FAIL | no |
| MG2 | 11 | run_it011 | 22233344555 | 900.7 | -27.1% | +7.8% | 4.729 | 6.407 | 0.0564 | -0.0386 | +0.1613 | -0.0066 | FAIL | FAIL | -0.0299 | +0.1844 | -0.0039 | FAIL | FAIL | no |

frozen reference /opt/relion-opt-tools/testbed/runs/EMPIAR-10097/baseline-50k-r1: 0.143 4.7588 Å, 0.5 6.2227 Å, meanFSC 0.0603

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
