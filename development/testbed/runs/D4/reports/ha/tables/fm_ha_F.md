# Per-iteration table: ha/F

- run dir: `/opt/relion-opt-tools/testbed/runs/D4/fm/ha/F`
- iterations: it000..it010; own updates: 7; forked from checkpoint it003
- wall of own updates (incl. final joined iteration): 831.9 s (from the checkpoint rewrite; excludes the fork start-up)
- res_A = half1 rlnCurrentResolution; hp = HEALPix order (itNNN_sampling.star); ang_deg = finest angular step; wall_s = optimiser.star time minus the previous one (prefix rows: origin run's times)

- no runmon.csv: AC/clock status unknown

| iter | src | res_A | img | hp | ang_deg | local | off_range | off_step | d_ang | d_off | ng_res | ng_hid | acc_rot | pmax | wall_s | cum_s |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | prefix:trunk | inf | 0 | 2 | 7.5000 | no | 6.550 | 2.620 | 999.000 | 999.000 | 0 | 0 | 999.000 | 0.0000 |  |  |
| 1 | prefix:trunk | 30.487 | 42 | 2 | 7.5000 | no | 6.550 | 2.620 | 98.000 | 2.949 | 1 | 0 | 999.000 | 1.0000 | 99.4 |  |
| 2 | prefix:trunk | 16.768 | 86 | 2 | 7.5000 | no | 6.550 | 2.620 | 36.388 | 3.040 | 0 | 0 | 2.934 | 0.5712 | 43.5 |  |
| 3 | ckpt | 9.864 | 104 | 2 | 7.5000 | no | 6.550 | 2.620 | 32.369 | 2.931 | 0 | 0 | 7.330 | 0.2583 |  |  |
| 4 | own | 8.599 | 132 | 3 | 3.7500 | no | 6.550 | 2.620 | 18.373 | 2.116 | 0 | 0 | 5.390 | 0.2940 | 101.7 | 101.7 |
| 5 | own | 8.180 | 142 | 3 | 3.7500 | no | 6.550 | 2.620 | 11.217 | 1.758 | 0 | 0 | 3.855 | 0.5173 | 101.2 | 202.9 |
| 6 | own | 8.180 | 146 | 3 | 3.7500 | no | 6.550 | 2.620 | 8.908 | 1.514 | 1 | 0 | 3.000 | 0.6713 | 97.1 | 300.0 |
| 7 | own | 7.799 | 146 | 4 | 1.8750 | yes | 3.785 | 1.751 | 2.016 | 0.652 | 0 | 0 | 2.722 | 0.3442 | 59.9 | 359.9 |
| 8 | own | 7.985 | 150 | 4 | 1.8750 | yes | 3.785 | 1.751 | 1.383 | 0.501 | 1 | 1 | 2.365 | 0.4187 | 59.7 | 419.6 |
| 9 | own | 7.985 | 148 | 5 | 0.9375 | yes | 2.507 | 1.592 | 0.873 | 0.360 | 1 | 0 | 2.252 | 0.1538 | 99.2 | 518.9 |
| 10 | own | 7.985 | 148 | 5 | 0.9375 | yes | 2.507 | 1.592 | 0.597 | 0.316 | 2 | 1 | 2.133 | 0.1681 | 91.2 | 610.1 |
| final | own (joined) | 6.097 | 256 |  |  |  |  |  |  |  |  |  |  | 0.1845 | 221.8 | 831.9 |
