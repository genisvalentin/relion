# D4 global-only campaign (GO / GOF) - final table

Build `builds/D4G` @ `d0c064d2` (wp/D4-global). GO = `RELION_D4_LADDER_GLOBAL=1` (passes 2..8 on the order-2 grid, never local); GOF = GO + `--auto_resol_angles --auto_ignore_angles`. Forks `--continue` from the native trunk it003 (BG: `fp3/trunk/bg`; HA/RIB: the same-session `global/trunk/{ha,rib}` = `native-trunk3`).

| run | updates | schedule | max stage | finest deg | wall_own_s | vs same-session native % | fsc0143 | fsc05 | d0143 | d05 | gate vs cont / vs trunk |
|---|---|---|---|---|---|---|---|---|---|---|---|
| bg/GO | 19 | 2222222222222222222222 | 6 | 0.4688 | 155.1 | +17.1% | 3.288 | 3.838 | +0.2778 | +0.3445 | FAIL / FAIL |
| bg/GOF | 11 | 22222222222222 | 6 | 0.4688 | 105.6 | -20.3% | 3.250 | 3.837 | +0.2397 | +0.3432 | FAIL / FAIL |
| ha/GO | 11 | 22222222222222 | 4 | 1.875 | 864.3 | -34.5% | 5.364 | 6.966 | +0.5916 | +0.7106 | FAIL / FAIL |
| ha/GOF | 6 | 222222222 | 4 | 1.875 | 577.4 | -56.2% | 5.383 | 7.004 | +0.6104 | +0.7482 | FAIL / FAIL |
| rib/GO | 29 | 22222222222222222222222222222222 | 7 | 0.2344 | 2555.4 | +82.3% | 4.249 | 6.208 | +0.4673 | +1.3940 | FAIL / FAIL |
| rib/GOF | 12 | 222222222222222 | 7 | 0.2344 | 1279.7 | -8.7% | 4.239 | 6.426 | +0.4572 | +1.6119 | FAIL / FAIL |

- HA GO: masked 0.5 crossing 6.966 A -> OUTSIDE the 6.22-6.29 A band
- HA GOF: masked 0.5 crossing 7.004 A -> OUTSIDE the 6.22-6.29 A band
- HA native-trunk3: masked 0.5 crossing 6.226 A -> INSIDE the 6.22-6.29 A band

- updates = own updates after the it003 fork; schedule = HEALPix order per iteration
- max stage / finest deg from the D4L per-iteration lines (global passes only, `local=no`)
- wall_own_s from `refine_report.py compare` (checkpoint rewrite -> final joined model, excludes fork start-up)
- vs same-session native = wall_from_K_s(run) / wall_from_K_s(native trunk) - 1 (BG native-trunk2, HA/RIB native-trunk3)
- d0143 / d05 = corrected post-processed crossing minus the native cont reference; gate = campaign 0.10 A gate (abs delta <= 0.10 A on both crossings, grid match) vs native cont and vs the same-session native trunk
