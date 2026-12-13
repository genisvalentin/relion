# Per-iteration table: bg/F-2

- run dir: `/opt/relion-opt-tools/testbed/runs/D4/fm/bg/F-2`
- iterations: it000..it014; own updates: 11; forked from checkpoint it003
- wall of own updates (incl. final joined iteration): 94.3 s (from the checkpoint rewrite; excludes the fork start-up)
- res_A = half1 rlnCurrentResolution; hp = HEALPix order (itNNN_sampling.star); ang_deg = finest angular step; wall_s = optimiser.star time minus the previous one (prefix rows: origin run's times)

- no runmon.csv: AC/clock status unknown

| iter | src | res_A | img | hp | ang_deg | local | off_range | off_step | d_ang | d_off | ng_res | ng_hid | acc_rot | pmax | wall_s | cum_s |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | prefix:trunk | inf | 0 | 2 | 7.5000 | no | 6.220 | 2.488 | 999.000 | 999.000 | 0 | 0 | 999.000 | 0.0000 |  |  |
| 1 | prefix:trunk | 53.077 | 32 | 2 | 7.5000 | no | 6.220 | 2.488 | 36.409 | 3.609 | 1 | 0 | 999.000 | 1.0000 | 7.0 |  |
| 2 | prefix:trunk | 12.739 | 76 | 2 | 7.5000 | no | 6.220 | 2.488 | 31.289 | 2.875 | 0 | 0 | 17.080 | 0.0319 | 16.3 |  |
| 3 | ckpt | 9.952 | 74 | 2 | 7.5000 | no | 6.220 | 2.488 | 21.495 | 2.427 | 0 | 0 | 8.475 | 0.3270 |  |  |
| 4 | own | 7.767 | 128 | 3 | 3.7500 | no | 4.043 | 1.826 | 5.187 | 1.083 | 0 | 0 | 2.532 | 0.6939 | 5.9 | 5.9 |
| 5 | own | 7.767 | 146 | 3 | 3.7500 | no | 4.043 | 1.826 | 2.651 | 0.607 | 1 | 0 | 1.189 | 0.9090 | 6.5 | 12.3 |
| 6 | own | 6.776 | 146 | 4 | 1.8750 | yes | 3.035 | 0.932 | 1.687 | 0.406 | 0 | 0 | 1.009 | 0.7313 | 5.2 | 17.6 |
| 7 | own | 6.635 | 158 | 4 | 1.8750 | yes | 3.035 | 0.932 | 1.212 | 0.277 | 0 | 1 | 0.736 | 0.8372 | 5.8 | 23.3 |
| 8 | own | 6.635 | 160 | 4 | 1.8750 | yes | 3.035 | 0.932 | 1.160 | 0.251 | 1 | 2 | 0.669 | 0.8513 | 5.6 | 29.0 |
| 9 | own | 4.825 | 160 | 5 | 0.9375 | yes | 1.253 | 0.706 | 0.752 | 0.195 | 0 | 0 | 0.662 | 0.7459 | 6.7 | 35.7 |
| 10 | own | 4.825 | 196 | 5 | 0.9375 | yes | 1.253 | 0.706 | 0.505 | 0.143 | 1 | 1 | 0.575 | 0.8018 | 6.8 | 42.5 |
| 11 | own | 4.615 | 196 | 6 | 0.4688 | yes | 0.840 | 0.560 | 0.334 | 0.116 | 0 | 0 | 0.559 | 0.6123 | 7.4 | 49.9 |
| 12 | own | 4.615 | 202 | 6 | 0.4688 | yes | 0.840 | 0.560 | 0.275 | 0.112 | 1 | 1 | 0.528 | 0.6177 | 7.5 | 57.5 |
| 13 | own | 4.615 | 202 | 7 | 0.2344 | yes | 0.840 | 0.560 | 0.174 | 0.072 | 1 | 0 | 0.518 | 0.3104 | 10.3 | 67.8 |
| 14 | own | 4.615 | 202 | 7 | 0.2344 | yes | 0.840 | 0.560 | 0.146 | 0.131 | 2 | 1 | 0.510 | 0.2856 | 10.2 | 78.0 |
| final | own (joined) | 3.747 | 256 |  |  |  |  |  |  |  |  |  |  | 0.2907 | 16.3 | 94.3 |
