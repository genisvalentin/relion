# Per-iteration table: bg/MG-2

- run dir: `/opt/relion-opt-tools/testbed/runs/D4/fm/bg/MG-2`
- iterations: it000..it014; own updates: 11; forked from checkpoint it003
- wall of own updates (incl. final joined iteration): 98.8 s (from the checkpoint rewrite; excludes the fork start-up)
- res_A = half1 rlnCurrentResolution; hp = HEALPix order (itNNN_sampling.star); ang_deg = finest angular step; wall_s = optimiser.star time minus the previous one (prefix rows: origin run's times)

- no runmon.csv: AC/clock status unknown

| iter | src | res_A | img | hp | ang_deg | local | off_range | off_step | d_ang | d_off | ng_res | ng_hid | acc_rot | pmax | wall_s | cum_s |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | prefix:trunk | inf | 0 | 2 | 7.5000 | no | 6.220 | 2.488 | 999.000 | 999.000 | 0 | 0 | 999.000 | 0.0000 |  |  |
| 1 | prefix:trunk | 53.077 | 32 | 2 | 7.5000 | no | 6.220 | 2.488 | 36.409 | 3.609 | 1 | 0 | 999.000 | 1.0000 | 7.0 |  |
| 2 | prefix:trunk | 12.739 | 76 | 2 | 7.5000 | no | 6.220 | 2.488 | 31.289 | 2.875 | 0 | 0 | 17.080 | 0.0319 | 16.3 |  |
| 3 | ckpt | 9.952 | 74 | 2 | 7.5000 | no | 6.220 | 2.488 | 21.495 | 2.427 | 0 | 0 | 8.475 | 0.3270 |  |  |
| 4 | own | 7.767 | 128 | 3 | 3.7500 | no | 4.043 | 1.826 | 5.187 | 1.083 | 0 | 0 | 2.532 | 0.6939 | 5.8 | 5.8 |
| 5 | own | 7.767 | 146 | 3 | 3.7500 | no | 4.043 | 1.826 | 2.651 | 0.607 | 1 | 0 | 1.189 | 0.9090 | 6.6 | 12.4 |
| 6 | own | 6.776 | 146 | 4 | 1.8750 | yes | 3.035 | 0.932 | 1.699 | 0.409 | 0 | 0 | 1.009 | 0.7315 | 5.4 | 17.8 |
| 7 | own | 6.635 | 158 | 4 | 1.8750 | yes | 3.035 | 0.932 | 1.215 | 0.282 | 0 | 1 | 0.735 | 0.8371 | 5.8 | 23.7 |
| 8 | own | 6.635 | 160 | 4 | 1.8750 | yes | 3.035 | 0.932 | 1.162 | 0.254 | 1 | 2 | 0.669 | 0.8501 | 5.6 | 29.3 |
| 9 | own | 4.825 | 160 | 5 | 0.9375 | yes | 1.270 | 0.704 | 0.750 | 0.193 | 0 | 0 | 0.662 | 0.7434 | 7.5 | 36.8 |
| 10 | own | 4.825 | 196 | 5 | 0.9375 | yes | 1.270 | 0.704 | 0.504 | 0.139 | 1 | 1 | 0.574 | 0.8016 | 6.9 | 43.7 |
| 11 | own | 4.615 | 196 | 6 | 0.4688 | yes | 0.840 | 0.560 | 0.333 | 0.117 | 0 | 0 | 0.559 | 0.6135 | 11.3 | 55.0 |
| 12 | own | 4.615 | 202 | 6 | 0.4688 | yes | 0.840 | 0.560 | 0.274 | 0.113 | 1 | 1 | 0.529 | 0.6193 | 8.5 | 63.5 |
| 13 | own | 4.615 | 202 | 7 | 0.2344 | yes | 0.840 | 0.560 | 0.173 | 0.071 | 1 | 0 | 0.519 | 0.3117 | 10.0 | 73.4 |
| 14 | own | 4.615 | 202 | 7 | 0.2344 | yes | 0.840 | 0.560 | 0.147 | 0.131 | 2 | 1 | 0.510 | 0.2859 | 9.9 | 83.3 |
| final | own (joined) | 3.747 | 256 |  |  |  |  |  |  |  |  |  |  | 0.2909 | 15.5 | 98.8 |
