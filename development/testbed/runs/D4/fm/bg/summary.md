# bg: D4 F/M/MG summary (builds/D4M 9acefb04; forks from trunk it003)

Harness rows (d4p3_fork.sh, vs frozen ref; NOTE its update count/schedule cover only iterations with maps, i.e. from it003) are in harness_rows.md.

Native suffix wall (mean of cnf-1, cnf-2) = 130.3 s

| run | updates (from it01) | last ckpt | schedule | suffix wall s | vs native cont | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| trunk | 20 | run_it020 | 22222222334455566777 | 130.0 | -0.3% | 3.010 | 3.493 | 0.4973 | +0.0000 | +0.0000 | +0.0000 | PASS | PASS | +0.0007 | -0.0003 | +0.0002 | PASS | PASS |
| cnf-1 | 20 | run_it020 | 22222222334455566777 | 130.1 | -0.2% | 3.010 | 3.494 | 0.4973 | -0.0003 | +0.0005 | +0.0001 | PASS | PASS | +0.0004 | +0.0002 | +0.0003 | PASS | PASS |
| cnf-2 | 20 | run_it020 | 22222222334455566777 | 130.6 | +0.2% | 3.010 | 3.494 | 0.4973 | -0.0003 | +0.0005 | +0.0001 | PASS | PASS | +0.0003 | +0.0003 | +0.0003 | PASS | PASS |
| F | 14 | run_it014 | 22233444556677 | 92.6 | -29.0% | 3.019 | 3.489 | 0.5004 | +0.0086 | -0.0049 | +0.0032 | PASS | PASS | +0.0092 | -0.0051 | +0.0034 | PASS | PASS |
| F-2 | 14 | run_it014 | 22233444556677 | 97.6 | -25.1% | 3.017 | 3.488 | 0.5006 | +0.0063 | -0.0049 | +0.0033 | PASS | PASS | +0.0070 | -0.0052 | +0.0035 | PASS | PASS |
| M | 14 | run_it014 | 22233444556677 | 100.7 | -22.7% | 3.017 | 3.489 | 0.5007 | +0.0065 | -0.0040 | +0.0034 | PASS | PASS | +0.0072 | -0.0043 | +0.0036 | PASS | PASS |
| M-2 | 14 | run_it014 | 22233444556677 | 101.2 | -22.4% | 3.017 | 3.489 | 0.5007 | +0.0064 | -0.0040 | +0.0034 | PASS | PASS | +0.0070 | -0.0042 | +0.0036 | PASS | PASS |
| MG | 14 | run_it014 | 22233444556677 | 102.6 | -21.3% | 3.017 | 3.489 | 0.5007 | +0.0064 | -0.0039 | +0.0034 | PASS | PASS | +0.0071 | -0.0042 | +0.0036 | PASS | PASS |
| MG-2 | 14 | run_it014 | 22233444556677 | 101.6 | -22.1% | 3.017 | 3.489 | 0.5007 | +0.0065 | -0.0043 | +0.0035 | PASS | PASS | +0.0071 | -0.0046 | +0.0037 | PASS | PASS |

frozen reference /opt/relion-opt-tools/testbed/runs/INT3/verify-default-1/default/run: 0.143 3.0098 Å, 0.5 3.4937 Å, meanFSC 0.4970
