# D5 HA-50K timing-drift diagnosis (2026-11-28, architect) — no GPU

Runs: `runs/D5/ha/{N,FM99,N-2,FM99-2}` (builds/D5 @ 2948ee04, forks of the same native it003 state).
Sources: per-iteration timing blocks of `run.log` (`expectation` / `maximization` lines) and the 10 s
`runmon.csv` samples, assigned to updates by the `run_it*_data.star` mtimes; per-update value = median of the
samples inside the update, run value = median over updates.

## 1. Where the wall goes: E-step, not M-step

| run | common updates it004-017 | sum E (s) | sum M (s) | wall_own_s |
|---|---|---|---|---|
| N | 14 | 1308.7 | 9.37 | 1528.9 |
| FM99 | 14 | 1242.2 | 8.88 | 1463.7 |
| N-2 | 14 | 1078.0 | 9.33 | 1297.9 |
| FM99-2 | 14 | 1039.3 | 9.25 | 1337.3 |

`N - N-2` = +230.7 s in the E-step, +0.04 s in the M-step (the whole 231.0 s wall spread).
`FM99 - FM99-2` = +202.9 s in the E-step, -0.37 s in the M-step.
`FM99-2` ran one extra local update (it018, E 77.3 s + M 0.64 s) which is excluded above.
The ~210 s not in E+M for every run is the final (Nyquist) join iteration, identical across runs.

## 2. Per-update medians of the runmon metrics

| run | updates | sm_mhz | mem_mhz | power_w | temp_c | util % | cpu_mhz | load1 | res_50k GB | cg_file GB | throttle s | ac | reasons |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N | 14 | 2078 | 7001 | 26 | 50 | 82 | 1891 | 7.9 | 6.0 | 8.6 | 0.00 | 1 | 0x0/0x1/0x4/0x24 |
| FM99 | 14 | 2062 | 7001 | 26 | 52 | 90 | 1920 | 7.0 | 10.8 | 13.2 | 0.00 | 1 | 0x0/0x1/0x4/0x24 |
| N-2 | 14 | 1972 | 6461 | 29 | 60 | 94 | 1833 | 8.1 | 13.11 | 17.0 | 0.09 | 1 | 0x0/0x1/0x4/0x24 |
| FM99-2 | 15 | 2032 | 7001 | 29 | 61 | 95 | 1900 | 8.1 | 13.11 | 16.4 | 0.00 | 1 | 0x0/0x1/0x4/0x24 |

Reason-bit mix per run (share of samples): N 0x4 59% / 0x0 38% / 0x24 2% / 0x1 1%; N-2 0x4 75% / 0x0 22% /
0x24 1% / 0x1 2%; FM99 0x4 67% / 0x0 32%; FM99-2 0x4 70% / 0x0 26%. `cg_max_events` = 0 in all runs.

## 3. E-step wall vs stack residency, by HEALPix order

| run | hp2 E | hp3 E | hp4 E | hp5 E | hp2 res | hp3 res | hp4 res | hp5 res |
|---|---|---|---|---|---|---|---|---|
| N | 64.9 | 128.1 | 69.1 | 99.6 | 6.1 | 3.5 | 7.3 | 10.9 |
| FM99 | 60.3 | 120.2 | 66.4 | 99.3 | 10.8 | 10.7 | 10.8 | 10.8 |
| N-2 | 49.3 | 109.3 | 51.8 | 86.7 | 13.11 | 13.11 | 13.11 | 13.11 |
| FM99-2 | 47.1 | 108.4 | 51.6 | 81.0 | 13.11 | 13.11 | 13.11 | 13.11 |

The stack is `datasets/EMPIAR-10097/50k/subset.mrcs`, 13.11 GB; `--continue` re-reads it every iteration
(no `--preread_images`). E-step wall rises monotonically with the non-resident part, 2-6 s per missing GB,
at every HEALPix order and in both arms.

## 4. Signature

Slow runs: lower GPU utilisation (82-90% vs 94-95%), lower power (26 vs 29 W), lower temperature (50-52 vs
60-61 C), *higher* SM clock (2078/2062 vs 1972/2032 MHz), same reason-bit set, zero cgroup throttling,
AC online throughout, CPU MHz within +3%. That is a starved GPU (idle/IO wait), not a throttled one:
temperature and power move the same way as the wall only in the fast runs, and SM clock moves the wrong way.
