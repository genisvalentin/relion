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
