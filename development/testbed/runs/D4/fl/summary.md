# bg: D4 FL summary (builds/D4M2 50401370; N2 from trunk it003, FL from N2 it010)

Harness rows (d4p3_fork.sh, vs frozen ref; NOTE update count/schedule cover only iterations with maps) are in harness_rows.md.

- Last global update in N2 (`order < 4`): **g = 10** (`run_it010`)
- N2 launcher wall (from it003): **132.8 s** (prefix it004..it010: 44.0 s; suffix from it010 to final: **88.2 s** by model.star mtimes, 88.2 s by optimiser.star mtimes)
- Earlier native cont suffix wall (from it003, cnf-1, cnf-2): 130.3 s; Arm F suffix wall (from it003, F, F-2): 95.1 s

| run | fork from | updates (from it01) | last ckpt | schedule | wall from it003 s | vs N2 total | suffix from it010 s | vs N2 suffix(g) | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs N2 Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| trunk | it000 | 20 | run_it020 | 22222222334455566777 | 130.0 | -2.1% | – | – | 3.010 | 3.493 | 0.4973 | +0.0000 | +0.0000 | +0.0000 | PASS | PASS | +0.0007 | -0.0003 | +0.0002 | PASS | PASS | +0.0003 | -0.0006 | -0.0000 | PASS | PASS |
| native_cnf-1 | trunk:it003 | 20 | run_it020 | 22222222334455566777 | 130.1 | -2.0% | – | – | 3.010 | 3.494 | 0.4973 | -0.0003 | +0.0005 | +0.0001 | PASS | PASS | +0.0004 | +0.0002 | +0.0003 | PASS | PASS | -0.0001 | -0.0001 | +0.0000 | PASS | PASS |
| native_cnf-2 | trunk:it003 | 20 | run_it020 | 22222222334455566777 | 130.6 | -1.7% | – | – | 3.010 | 3.494 | 0.4973 | -0.0003 | +0.0005 | +0.0001 | PASS | PASS | +0.0003 | +0.0003 | +0.0003 | PASS | PASS | -0.0001 | -0.0000 | +0.0000 | PASS | PASS |
| F | trunk:it003 | 14 | run_it014 | 22233444556677 | 92.6 | -30.3% | – | – | 3.019 | 3.489 | 0.5004 | +0.0086 | -0.0049 | +0.0032 | PASS | PASS | +0.0092 | -0.0051 | +0.0034 | PASS | PASS | +0.0088 | -0.0054 | +0.0031 | PASS | PASS |
| F-2 | trunk:it003 | 14 | run_it014 | 22233444556677 | 97.6 | -26.5% | – | – | 3.017 | 3.488 | 0.5006 | +0.0063 | -0.0049 | +0.0033 | PASS | PASS | +0.0070 | -0.0052 | +0.0035 | PASS | PASS | +0.0066 | -0.0055 | +0.0033 | PASS | PASS |
| N2 | trunk:it003 | 20 | run_it020 | 22222222334455566777 | 132.8 | +0.0% | 88.2 | +0.0% | 3.010 | 3.494 | 0.4973 | -0.0003 | +0.0006 | +0.0000 | PASS | PASS | +0.0004 | +0.0003 | +0.0003 | PASS | PASS | +0.0000 | +0.0000 | +0.0000 | PASS | PASS |
| FL | N2:it010 | 18 | run_it018 | 222222223344555677 | 119.9 (N2[4..10]+FL) | -9.7% | 75.9 | -14.0% | 3.010 | 3.488 | 0.5027 | -0.0006 | -0.0057 | +0.0054 | PASS | FAIL | +0.0001 | -0.0059 | +0.0057 | PASS | FAIL | -0.0003 | -0.0062 | +0.0054 | PASS | FAIL |
| FL-2 | N2:it010 | 18 | run_it018 | 222222223344555677 | 118.8 (N2[4..10]+FL) | -10.5% | 74.8 | -15.2% | 3.010 | 3.488 | 0.5027 | -0.0004 | -0.0056 | +0.0054 | PASS | FAIL | +0.0003 | -0.0058 | +0.0056 | PASS | FAIL | -0.0001 | -0.0061 | +0.0054 | PASS | FAIL |

trunk /opt/relion-opt-tools/testbed/runs/D4/pass3b/bg2/trunk/run: 0.143 3.0104 Å, 0.5 3.4934 Å, meanFSC 0.4973
frozen reference /opt/relion-opt-tools/testbed/runs/INT3/verify-default-1/default/run: 0.143 3.0098 Å, 0.5 3.4937 Å, meanFSC 0.4970

# ha: D4 FL summary (builds/D4M2 50401370; N2 from trunk it003, FL from N2 it011)

Harness rows (d4p3_fork.sh, vs frozen ref; NOTE update count/schedule cover only iterations with maps) are in harness_rows.md.

- Last global update in N2 (`order < 4`): **g = 11** (`run_it011`)
- N2 launcher wall (from it003): **1243.5 s** (prefix it004..it011: 667.0 s; suffix from it011 to final: **576.1 s** by model.star mtimes, 576.1 s by optimiser.star mtimes)
- Earlier native cont suffix wall (from it003, cont): 1235.4 s; Arm F suffix wall (from it003, F): 835.8 s

| run | fork from | updates (from it01) | last ckpt | schedule | wall from it003 s | vs N2 total | suffix from it011 s | vs N2 suffix(g) | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs N2 Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | 0.5 in 6.22–6.29 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| trunk | it000 | 16 | run_it016 | 2222223333344555 | 1215.7 | -2.2% | – | – | 4.767 | 6.246 | 0.0631 | +0.0000 | +0.0000 | +0.0000 | PASS | PASS | +0.0086 | +0.0231 | +0.0027 | PASS | FAIL | -0.0101 | -0.0218 | +0.0031 | PASS | FAIL | yes |
| native_cont | trunk:it003 | 16 | run_it016 | 2222223333344555 | 1235.4 | -0.7% | – | – | 4.773 | 6.255 | 0.0620 | +0.0053 | +0.0097 | -0.0011 | PASS | PASS | +0.0139 | +0.0328 | +0.0016 | PASS | FAIL | -0.0048 | -0.0121 | +0.0020 | PASS | PASS | yes |
| F | trunk:it003 | 10 | run_it010 | 2223334455 | 835.8 | -32.8% | – | – | 4.775 | 6.434 | 0.0592 | +0.0074 | +0.1881 | -0.0038 | FAIL | FAIL | +0.0160 | +0.2112 | -0.0011 | FAIL | FAIL | -0.0027 | +0.1663 | -0.0008 | FAIL | FAIL | no |
| N2 | trunk:it003 | 16 | run_it016 | 2222223333344555 | 1243.5 | +0.0% | 576.1 | +0.0% | 4.777 | 6.268 | 0.0600 | +0.0101 | +0.0218 | -0.0031 | PASS | FAIL | +0.0187 | +0.0449 | -0.0003 | PASS | FAIL | +0.0000 | +0.0000 | +0.0000 | PASS | PASS | yes |
| FL | N2:it011 | 16 | run_it016 | 2222223333344555 | 1227.9 (N2[4..11]+FL) | -1.3% | 560.9 | -2.6% | 4.777 | 6.269 | 0.0600 | +0.0098 | +0.0228 | -0.0031 | PASS | FAIL | +0.0184 | +0.0459 | -0.0004 | PASS | FAIL | -0.0003 | +0.0010 | -0.0000 | PASS | PASS | yes |

trunk /opt/relion-opt-tools/testbed/runs/D4/pass3c/ha/trunk/run: 0.143 4.7674 Å, 0.5 6.2458 Å, meanFSC 0.0631
frozen reference /opt/relion-opt-tools/testbed/runs/EMPIAR-10097/baseline-50k-r1: 0.143 4.7588 Å, 0.5 6.2227 Å, meanFSC 0.0603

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
