# ha: D4 F/M/MG summary (builds/D4M 9acefb04; forks from trunk it003)

Harness rows (d4p3_fork.sh, vs frozen ref; NOTE its update count/schedule cover only iterations with maps, i.e. from it003) are in harness_rows.md.

Native suffix wall (mean of cont) = 1235.4 s

| run | updates (from it01) | last ckpt | schedule | suffix wall s | vs native cont | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | 0.5 in 6.22–6.29 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| trunk | 16 | run_it016 | 2222223333344555 | 1215.7 | -1.6% | 4.767 | 6.246 | 0.0631 | +0.0000 | +0.0000 | +0.0000 | PASS | PASS | +0.0086 | +0.0231 | +0.0027 | PASS | FAIL | yes |
| cont | 16 | run_it016 | 2222223333344555 | 1235.4 | +0.0% | 4.773 | 6.255 | 0.0620 | +0.0053 | +0.0097 | -0.0011 | PASS | PASS | +0.0139 | +0.0328 | +0.0016 | PASS | FAIL | yes |
| F | 10 | run_it010 | 2223334455 | 835.8 | -32.3% | 4.775 | 6.434 | 0.0592 | +0.0074 | +0.1881 | -0.0038 | FAIL | FAIL | +0.0160 | +0.2112 | -0.0011 | FAIL | FAIL | no |

frozen reference /opt/relion-opt-tools/testbed/runs/EMPIAR-10097/baseline-50k-r1: 0.143 4.7588 Å, 0.5 6.2227 Å, meanFSC 0.0603
