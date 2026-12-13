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
