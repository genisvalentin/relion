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
