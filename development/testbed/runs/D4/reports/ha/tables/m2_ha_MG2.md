# Per-iteration table: ha/MG2

- run dir: `/opt/relion-opt-tools/testbed/runs/D4/m2/ha/MG2`
- iterations: it000..it011; own updates: 8; forked from checkpoint it003
- wall of own updates (incl. final joined iteration): 897.8 s (from the checkpoint rewrite; excludes the fork start-up)
- res_A = half1 rlnCurrentResolution; hp = HEALPix order (itNNN_sampling.star); ang_deg = finest angular step; wall_s = optimiser.star time minus the previous one (prefix rows: origin run's times)

- no runmon.csv: AC/clock status unknown

| iter | src | res_A | img | hp | ang_deg | local | off_range | off_step | d_ang | d_off | ng_res | ng_hid | acc_rot | pmax | wall_s | cum_s |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | prefix:trunk | inf | 0 | 2 | 7.5000 | no | 6.550 | 2.620 | 999.000 | 999.000 | 0 | 0 | 999.000 | 0.0000 |  |  |
| 1 | prefix:trunk | 30.487 | 42 | 2 | 7.5000 | no | 6.550 | 2.620 | 98.000 | 2.949 | 1 | 0 | 999.000 | 1.0000 | 99.4 |  |
| 2 | prefix:trunk | 16.768 | 86 | 2 | 7.5000 | no | 6.550 | 2.620 | 36.388 | 3.040 | 0 | 0 | 2.934 | 0.5712 | 43.5 |  |
| 3 | ckpt | 9.864 | 104 | 2 | 7.5000 | no | 6.550 | 2.620 | 32.369 | 2.931 | 0 | 0 | 7.330 | 0.2583 |  |  |
| 4 | own | 8.599 | 132 | 3 | 3.7500 | no | 6.550 | 2.620 | 18.373 | 2.116 | 0 | 0 | 5.390 | 0.2940 | 86.8 | 86.8 |
| 5 | own | 8.180 | 142 | 3 | 3.7500 | no | 6.550 | 2.620 | 11.217 | 1.758 | 0 | 0 | 3.855 | 0.5173 | 92.5 | 179.3 |
| 6 | own | 8.180 | 146 | 3 | 3.7500 | no | 6.550 | 2.620 | 8.906 | 1.514 | 1 | 0 | 3.000 | 0.6714 | 88.3 | 267.6 |
| 7 | own | 7.799 | 146 | 4 | 1.8750 | yes | 3.784 | 1.751 | 3.955 | 0.898 | 0 | 0 | 2.722 | 0.3879 | 60.7 | 328.3 |
| 8 | own | 7.985 | 150 | 4 | 1.8750 | yes | 3.784 | 1.751 | 2.096 | 0.638 | 1 | 0 | 2.369 | 0.4276 | 58.0 | 386.4 |
| 9 | own | 7.799 | 148 | 5 | 0.9375 | yes | 3.192 | 1.592 | 0.894 | 0.373 | 0 | 0 | 2.254 | 0.1535 | 101.9 | 488.3 |
| 10 | own | 7.985 | 150 | 5 | 0.9375 | yes | 3.192 | 1.592 | 0.610 | 0.319 | 1 | 1 | 2.117 | 0.1688 | 95.9 | 584.2 |
| 11 | own | 7.985 | 148 | 5 | 0.9375 | yes | 3.192 | 1.592 | 0.576 | 0.274 | 2 | 2 | 2.073 | 0.1853 | 90.4 | 674.6 |
| final | own (joined) | 6.097 | 256 |  |  |  |  |  |  |  |  |  |  | 0.1742 | 223.2 | 897.8 |
