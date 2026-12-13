# Per-iteration table: ha/FP3

- run dir: `/opt/relion-opt-tools/testbed/runs/D4/fp3/ha/FP3`
- iterations: it000..it010; own updates: 7; forked from checkpoint it003
- wall of own updates (incl. final joined iteration): 1577.2 s (from the checkpoint rewrite; excludes the fork start-up of 3.6 s)
- res_A = half1 rlnCurrentResolution; hp = HEALPix order (itNNN_sampling.star); ang_deg = finest angular step; wall_s = optimiser.star time minus the previous one (prefix rows: origin run's times)


| iter | src | res_A | img | hp | ang_deg | local | off_range | off_step | d_ang | d_off | ng_res | ng_hid | acc_rot | pmax | wall_s | cum_s | ac | sm_mhz |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | prefix:ha | inf | 0 | 2 | 7.5000 | no | 6.550 | 2.620 | 999.000 | 999.000 | 0 | 0 | 999.000 | 0.0000 |  |  |  |  |
| 1 | prefix:ha | 30.487 | 42 | 2 | 7.5000 | no | 6.550 | 2.620 | 98.000 | 2.949 | 1 | 0 | 999.000 | 1.0000 | 115.6 |  |  |  |
| 2 | prefix:ha | 16.768 | 86 | 2 | 7.5000 | no | 6.550 | 2.620 | 36.388 | 3.040 | 0 | 0 | 2.934 | 0.5712 | 60.2 |  |  |  |
| 3 | ckpt | 9.864 | 104 | 2 | 7.5000 | no | 6.550 | 2.620 | 32.370 | 2.931 | 0 | 0 | 7.330 | 0.2583 |  |  |  |  |
| 4 | own | 8.180 | 132 | 3 | 3.7500 | no | 6.550 | 2.620 | 18.369 | 2.120 | 0 | 0 | 5.390 | 0.0996 | 223.4 | 223.4 | yes | 1710 |
| 5 | own | 7.799 | 116 | 3 | 3.7500 | no | 6.550 | 2.620 | 10.713 | 1.748 | 0 | 0 | 3.765 | 0.2716 | 114.6 | 338.0 | yes | 2010 |
| 6 | own | 7.985 | 150 | 3 | 3.7500 | no | 6.550 | 2.620 | 8.214 | 1.493 | 1 | 0 | 2.819 | 0.4636 | 109.8 | 447.8 | yes | 1650 |
| 7 | own | 7.799 | 148 | 4 | 1.8750 | yes | 3.734 | 1.688 | 1.420 | 0.617 | 0 | 0 | 2.414 | 0.1359 | 123.7 | 571.5 | yes | 1928 |
| 8 | own | 7.799 | 150 | 4 | 1.8750 | yes | 3.734 | 1.688 | 0.909 | 0.471 | 1 | 1 | 2.199 | 0.1717 | 107.3 | 678.8 | yes | 1972 |
| 9 | own | 7.985 | 150 | 5 | 0.9375 | yes | 2.385 | 1.590 | 0.575 | 0.381 | 1 | 0 | 2.064 | 0.0337 | 420.1 | 1098.8 | yes | 1785 |
| 10 | own | 7.985 | 120 | 5 | 0.9375 | yes | 2.385 | 1.590 | 0.398 | 0.263 | 2 | 1 | 2.006 | 0.0385 | 256.0 | 1354.8 | yes | 1845 |
| final | own (joined) | 6.097 | 256 |  |  |  |  |  |  |  |  |  |  | 0.1815 | 222.3 | 1577.2 | yes | 1755 |
