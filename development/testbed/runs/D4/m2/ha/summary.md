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
