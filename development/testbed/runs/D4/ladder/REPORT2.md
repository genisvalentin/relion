# D4 pass-ladder campaign — REPORT2

Chain: `cd /opt/relion-opt-tools/testbed/runs/D4/ladder && ./run_ladder2.sh bg:R5 bg:R7 bg:PLF-2 ha:PLF rib:PLF > chain2.out 2>&1`
Build `builds/D4L` (source.sha 274fc274, `RELION_D4_LADDER=1`), forks via `d4p3_fork.sh` (both locks + AC guard + runmon + SCORE_LOCK).
All five arms completed with `EXIT_CODE 0`; `CHAIN_DONE` at 2026-11-27T00:51:04Z. The first arm waited ~8.6 min on
`/tmp/relion-opt-build-or-bench.lock` (another agent's D4M2 FL campaign, runs/D4/fl/rib/FL, finished 00:14:11Z); no lock was bypassed.

Note on the harness row: `d4p3_fork.sh` appends only the data row to `<sp>/<name>.fork.log` / `summary.md`; **no column-header
line is printed** by the harness. Column order is: `run | updates | schedule | wall (suffix) | 0.143 | 0.5 | meanFSC | Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 gate | strict gate`.
The `updates` field is `len(trajectory)-1`, i.e. it counts the checkpoint prefix for continued runs; the *own* update count is given separately below.

## 1. chain2.out (verbatim)

```
[2026-11-27T00:05:48Z] start bg/R5 ckpt=it005 from=/opt/relion-opt-tools/testbed/runs/D4/ladder/bg/PLF-v envs=[RELION_D4_LADDER=1] flags=[--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0 --auto_resol_angles --auto_ignore_angles]
[2026-11-27T00:14:28Z] done bg/R5
[2026-11-27T00:14:28Z] start bg/R7 ckpt=it007 from=/opt/relion-opt-tools/testbed/runs/D4/ladder/bg/PLF-v envs=[RELION_D4_LADDER=1] flags=[--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0 --auto_resol_angles --auto_ignore_angles]
[2026-11-27T00:16:30Z] done bg/R7
[2026-11-27T00:16:30Z] start bg/PLF-2 ckpt=it003 from=/opt/relion-opt-tools/testbed/runs/D4/pass3b/bg2/trunk envs=[RELION_D4_LADDER=1] flags=[--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0 --auto_resol_angles --auto_ignore_angles]
[2026-11-27T00:18:37Z] done bg/PLF-2
[2026-11-27T00:18:37Z] start ha/PLF ckpt=it003 from=/opt/relion-opt-tools/testbed/runs/D4/pass3c/ha/trunk envs=[RELION_D4_LADDER=1] flags=[--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0 --auto_resol_angles --auto_ignore_angles]
[2026-11-27T00:27:36Z] done ha/PLF
[2026-11-27T00:27:36Z] start rib/PLF ckpt=it003 from=/opt/relion-opt-tools/testbed/runs/D4/pass3c/rib/trunk envs=[RELION_D4_LADDER=1] flags=[--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0 --auto_resol_angles --auto_ignore_angles]
[2026-11-27T00:51:04Z] done rib/PLF
[2026-11-27T00:51:04Z] CHAIN_DONE
```

## 2. Per-run results

### bg/R5 (restart check from bg/PLF-v it005)

Harness row (verbatim):
`| R5 | 13 | 2222244556677 | 98.3 (suffix) | 3.005 | 3.490 | 0.4968 | -0.0044 | -0.0040 | -0.0003 | PASS | PASS |`

WALL_SECONDS **98.3**; own updates **11** (it006..it016).

| iter | rlnCurrentResolution | healpix order | local | wall s | stage | event | p3_ms | p4_ms |
|---|---|---|---|---|---|---|---|---|
| 6 | 7.767415 | 2 | no | 5.9 | 3 | none | 5270.4 | 0.0 |
| 7 | 7.582476 | 2 | no | 7.4 | 4 | S3->S4 | 6112.7 | 6564.7 |
| 8 | 7.582476 | 2 | no | 7.1 | 4 | none | 5910.7 | 6261.4 |
| 9 | 6.634667 | 4 | yes | 6.0 | 2 | S4->local | 0.0 | 0.0 |
| 10 | 6.634667 | 4 | yes | 5.5 | 2 | none | 0.0 | 0.0 |
| 11 | 4.825212 | 5 | yes | 6.6 | 2 | none | 0.0 | 0.0 |
| 12 | 4.825212 | 5 | yes | 6.6 | 2 | none | 0.0 | 0.0 |
| 13 | 4.615420 | 6 | yes | 6.9 | 2 | none | 0.0 | 0.0 |
| 14 | 4.615420 | 6 | yes | 7.1 | 2 | none | 0.0 | 0.0 |
| 15 | 4.615420 | 7 | yes | 10.0 | 2 | none | 0.0 | 0.0 |
| 16 | 4.615420 | 7 | yes | 9.8 | 2 | none | 0.0 | 0.0 |

`D4L ANOMALY` lines: **none**.

### bg/R7 (restart check from bg/PLF-v it007)

Harness row (verbatim):
`| R7 | 13 | 2222244556677 | 86.5 (suffix) | 3.006 | 3.490 | 0.4968 | -0.0036 | -0.0039 | -0.0002 | PASS | PASS |`

WALL_SECONDS **86.5**; own updates **9** (it008..it016).

| iter | rlnCurrentResolution | healpix order | local | wall s | stage | event | p3_ms | p4_ms |
|---|---|---|---|---|---|---|---|---|
| 8 | 7.582476 | 2 | no | 7.6 | 4 | none | 6188.5 | 6548.5 |
| 9 | 6.634667 | 4 | yes | 6.2 | 2 | S4->local | 0.0 | 0.0 |
| 10 | 6.634667 | 4 | yes | 5.5 | 2 | none | 0.0 | 0.0 |
| 11 | 4.825212 | 5 | yes | 6.6 | 2 | none | 0.0 | 0.0 |
| 12 | 4.825212 | 5 | yes | 6.6 | 2 | none | 0.0 | 0.0 |
| 13 | 4.615420 | 6 | yes | 6.9 | 2 | none | 0.0 | 0.0 |
| 14 | 4.615420 | 6 | yes | 7.1 | 2 | none | 0.0 | 0.0 |
| 15 | 4.615420 | 7 | yes | 9.9 | 2 | none | 0.0 | 0.0 |
| 16 | 4.615420 | 7 | yes | 9.9 | 2 | none | 0.0 | 0.0 |

`D4L ANOMALY` lines: **none**.

### bg/PLF-2 (timed BG repeat of the PLF ladder)

Harness row (verbatim):
`| PLF-2 | 13 | 2222244556677 | 108.4 (suffix) | 3.007 | 3.490 | 0.4961 | -0.0028 | -0.0036 | -0.0010 | PASS | PASS |`

WALL_SECONDS **108.4**; own updates **13** (it004..it016). (bg/PLF-v reference: 109.9 s, 3.006 / 3.490 / 0.4968, PASS PASS.)

| iter | rlnCurrentResolution | healpix order | local | wall s | stage | event | p3_ms | p4_ms |
|---|---|---|---|---|---|---|---|---|
| 4 | 8.165744 | 2 | no | 5.7 | 3 | S2->S3 | 5035.4 | 0.0 |
| 5 | 7.767415 | 2 | no | 5.7 | 3 | none | 5237.0 | 0.0 |
| 6 | 7.767415 | 2 | no | 5.8 | 3 | none | 5218.4 | 0.0 |
| 7 | 7.582476 | 2 | no | 7.2 | 4 | S3->S4 | 6121.9 | 6402.8 |
| 8 | 7.582476 | 2 | no | 7.2 | 4 | none | 6058.3 | 6510.7 |
| 9 | 6.634667 | 4 | yes | 6.1 | 2 | S4->local | 0.0 | 0.0 |
| 10 | 6.634667 | 4 | yes | 5.6 | 2 | none | 0.0 | 0.0 |
| 11 | 4.825212 | 5 | yes | 6.6 | 2 | none | 0.0 | 0.0 |
| 12 | 4.825212 | 5 | yes | 6.6 | 2 | none | 0.0 | 0.0 |
| 13 | 4.615420 | 6 | yes | 6.9 | 2 | none | 0.0 | 0.0 |
| 14 | 4.615420 | 6 | yes | 7.1 | 2 | none | 0.0 | 0.0 |
| 15 | 4.615420 | 7 | yes | 9.9 | 2 | none | 0.0 | 0.0 |
| 16 | 4.615420 | 7 | yes | 9.8 | 2 | none | 0.0 | 0.0 |

`D4L ANOMALY` lines: **none**.

### ha/PLF (50k HA, ladder + auto flags + --continue from trunk it003)

Harness row (verbatim):
`| PLF | 6 | 222222 | 522.6 (suffix) | 6.201 | 7.330 | 0.0070 | +1.4419 | +1.1077 | -0.0534 | FAIL | FAIL |`

WALL_SECONDS **522.6**; own updates **6** (it004..it009). The run **converged prematurely**: after it009 RELION logged
`Auto-refine: Resolution= 8.384 (no gain for 2 iter)` → `Refinement has converged, entering last iteration` and stopped,
so the ladder never reached local searches (schedule `222222`, all heapix order 2).

| iter | rlnCurrentResolution | healpix order | local | wall s | stage | event | p3_ms | p4_ms |
|---|---|---|---|---|---|---|---|---|
| 4 | 8.825263 | 2 | no | 76.2 | 3 | S2->S3 | 71256.7 | 0.0 |
| 5 | 8.598974 | 2 | no | 58.2 | 3 | none | 67592.6 | 0.0 |
| 6 | 8.598974 | 2 | no | 56.6 | 3 | none | 64142.7 | 0.0 |
| 7 | 8.179512 | 2 | no | 82.9 | 4 | S3->S4 | 79072.2 | 91283.6 |
| 8 | 8.179512 | 2 | no | 80.4 | 4 | none | 77627.8 | 87169.4 |
| 9 | 8.384000 | 2 | no | 78.8 | 4 | none | 76095.9 | 85211.4 |

`D4L ANOMALY` lines (all, verbatim):

```
D4L ANOMALY iter=9 has_fine_enough_angular_sampling fired during global ladder (stage=4 v=4 finest=1.875 acc_rot=2.581)
```

What the log shows after that: at iteration 10 RELION chose `Angular step= 7.5 degrees; local searches= false` (the native
"fine enough" rule reset the step to the base grid), the D4L line for that iteration is
`D4L iter=10 stage=2 v=2 finest=7.5 event=none ...` (ladder fell back to stage 2, v=2), and the run then reported no
resolution gain for 2 iterations and converged. Masked result 6.201 Å @0.143 / 7.330 Å @0.5 vs the native HA 0.5 FSC span
6.22–6.29 Å — outside the span and FAIL on both gates.

### rib/PLF (30k RIB, ladder + auto flags + --continue from trunk it003)

Harness row (verbatim):
`| PLF | 17 | 22222222445556777 | 1351.7 (suffix) | 3.830 | 5.037 | 0.5308 | +0.0499 | +0.2251 | -0.0256 | FAIL | FAIL |`

WALL_SECONDS **1351.7**; own updates **17** (it004..it020).

| iter | rlnCurrentResolution | healpix order | local | wall s | stage | event | p3_ms | p4_ms |
|---|---|---|---|---|---|---|---|---|
| 4 | 13.400000 | 2 | no | 66.3 | 3 | S2->S3 | 48824.3 | 0.0 |
| 5 | 11.485714 | 2 | no | 60.1 | 3 | none | 40169.1 | 0.0 |
| 6 | 10.963636 | 2 | no | 59.7 | 3 | none | 39651.0 | 0.0 |
| 7 | 10.486957 | 2 | no | 59.9 | 3 | none | 41101.9 | 0.0 |
| 8 | 10.263830 | 2 | no | 64.2 | 3 | none | 48446.7 | 0.0 |
| 9 | 10.263830 | 2 | no | 64.3 | 3 | none | 49118.8 | 0.0 |
| 10 | 9.276923 | 2 | no | 75.9 | 4 | S3->S4 | 53739.6 | 55978.7 |
| 11 | 9.276923 | 2 | no | 76.8 | 4 | none | 54034.0 | 56278.9 |
| 12 | 8.463158 | 4 | yes | 86.5 | 2 | S4->local | 0.0 | 0.0 |
| 13 | 8.463158 | 4 | yes | 56.1 | 2 | none | 0.0 | 0.0 |
| 14 | 7.908197 | 5 | yes | 58.9 | 2 | none | 0.0 | 0.0 |
| 15 | 7.780645 | 5 | yes | 65.8 | 2 | none | 0.0 | 0.0 |
| 16 | 7.780645 | 5 | yes | 66.0 | 2 | none | 0.0 | 0.0 |
| 17 | 7.780645 | 6 | yes | 67.1 | 2 | none | 0.0 | 0.0 |
| 18 | 7.657143 | 7 | yes | 89.8 | 2 | none | 0.0 | 0.0 |
| 19 | 7.657143 | 7 | yes | 93.7 | 2 | none | 0.0 | 0.0 |
| 20 | 7.657143 | 7 | yes | 93.0 | 2 | none | 0.0 | 0.0 |

`D4L ANOMALY` lines: **none**.

No `D4L ERROR` or `REPORT_ERROR` line appears in any of the five run.log files.

## 3. RESTART CHECK — bg/R5 (it005) and bg/R7 (it007) vs bg/PLF-v

Reference bg/PLF-v (unchanged continued run, 13 own updates, 109.9 s):
`| PLF-v | 13 | 2222244556677 | 109.9 (suffix) | 3.006 | 3.490 | 0.4968 | -0.0037 | -0.0036 | -0.0003 | PASS | PASS |`

### R5 vs PLF-v, iterations it6..it16

| iter | PLF-v stage/event | R5 stage/event | PLF-v order/res | R5 order/res | PLF-v p3_leaves/p4_leaves | R5 p3_leaves/p4_leaves | equal |
|---|---|---|---|---|---|---|---|
| 6 | 3/none | 3/none | 2/7.767415 | 2/7.767415 | 90920/0 | 90912/0 | stage/event/order/res yes, leaves differ |
| 7 | 4/S3->S4 | 4/S3->S4 | 2/7.582476 | 2/7.582476 | 257904/156584 | 257896/156600 | stage/event/order/res yes, leaves differ |
| 8 | 4/none | 4/none | 2/7.582476 | 2/7.582476 | 211152/111472 | 211168/111480 | stage/event/order/res yes, leaves differ |
| 9 | 2/S4->local | 2/S4->local | 4/6.634667 | 4/6.634667 | 0/0 | 0/0 | yes |
| 10 | 2/none | 2/none | 4/6.634667 | 4/6.634667 | 0/0 | 0/0 | yes |
| 11 | 2/none | 2/none | 5/4.825212 | 5/4.825212 | 0/0 | 0/0 | yes |
| 12 | 2/none | 2/none | 5/4.825212 | 5/4.825212 | 0/0 | 0/0 | yes |
| 13 | 2/none | 2/none | 6/4.615420 | 6/4.615420 | 0/0 | 0/0 | yes |
| 14 | 2/none | 2/none | 6/4.615420 | 6/4.615420 | 0/0 | 0/0 | yes |
| 15 | 2/none | 2/none | 7/4.615420 | 7/4.615420 | 0/0 | 0/0 | yes |
| 16 | 2/none | 2/none | 7/4.615420 | 7/4.615420 | 0/0 | 0/0 | yes |

Stage/event/order/resolution sequences identical to PLF-v: **yes** (first differing iteration: none).
Coarse-stage leaf counts differ by 8–16 leaves out of ~0.9–2.6e5 (≤0.01%), also seen between PLF-v and PLF-2 (90920 vs 90904 at it6).

### R7 vs PLF-v, iterations it8..it16

| iter | PLF-v stage/event | R7 stage/event | PLF-v order/res | R7 order/res | PLF-v p3_leaves/p4_leaves | R7 p3_leaves/p4_leaves | equal |
|---|---|---|---|---|---|---|---|
| 8 | 4/none | 4/none | 2/7.582476 | 2/7.582476 | 211152/111472 | 211160/111472 | stage/event/order/res yes, p3 leaves differ by 8 |
| 9 | 2/S4->local | 2/S4->local | 4/6.634667 | 4/6.634667 | 0/0 | 0/0 | yes |
| 10 | 2/none | 2/none | 4/6.634667 | 4/6.634667 | 0/0 | 0/0 | yes |
| 11 | 2/none | 2/none | 5/4.825212 | 5/4.825212 | 0/0 | 0/0 | yes |
| 12 | 2/none | 2/none | 5/4.825212 | 5/4.825212 | 0/0 | 0/0 | yes |
| 13 | 2/none | 2/none | 6/4.615420 | 6/4.615420 | 0/0 | 0/0 | yes |
| 14 | 2/none | 2/none | 6/4.615420 | 6/4.615420 | 0/0 | 0/0 | yes |
| 15 | 2/none | 2/none | 7/4.615420 | 7/4.615420 | 0/0 | 0/0 | yes |
| 16 | 2/none | 2/none | 7/4.615420 | 7/4.615420 | 0/0 | 0/0 | yes |

Stage/event/order/resolution sequences identical to PLF-v: **yes** (first differing iteration: none).

### Final gate rows

| run | 0.143 | 0.5 | meanFSC | Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | WALL_SECONDS |
|---|---|---|---|---|---|---|---|---|---|
| PLF-v | 3.006 | 3.490 | 0.4968 | -0.0037 | -0.0036 | -0.0003 | PASS | PASS | 109.9 |
| R5 (it005) | 3.005 | 3.490 | 0.4968 | -0.0044 | -0.0040 | -0.0003 | PASS | PASS | 98.3 |
| R7 (it007) | 3.006 | 3.490 | 0.4968 | -0.0036 | -0.0039 | -0.0002 | PASS | PASS | 86.5 |
| PLF-2 | 3.007 | 3.490 | 0.4961 | -0.0028 | -0.0036 | -0.0010 | PASS | PASS | 108.4 |

## 4. HA and RIB vs the native repeats / cont

rib/N2 **is finished** (2026-11-26T23:59:18Z, 1450.5 s); the FL campaign's rib/FL (continued from N2 it018) finished 00:14:11Z.

### HA

Native N2 row: `| N2 | 13 | 2223333344555 | 1243.5 (suffix) | 4.777 | 6.268 | 0.0600 | +0.0187 | +0.0449 | -0.0003 | PASS | FAIL |`
Native cont row: `| cont | 16 | 2222223333344555 | 1235.4 (suffix) | 4.773 | 6.255 | 0.0620 | +0.0139 | +0.0328 | +0.0016 | PASS | FAIL |`
PLF row:        `| PLF | 6 | 222222 | 522.6 (suffix) | 6.201 | 7.330 | 0.0070 | +1.4419 | +1.1077 | -0.0534 | FAIL | FAIL |`

| run | own updates | schedule | WALL_SECONDS | 0.143 | 0.5 | meanFSC | 0.10 | strict |
|---|---|---|---|---|---|---|---|---|
| ha/N2 (native) | 13 | 2223333344555 | 1243.5 | 4.777 | 6.268 | 0.0600 | PASS | FAIL |
| ha/cont (native) | 13 | 2222223333344555 | 1235.4 | 4.773 | 6.255 | 0.0620 | PASS | FAIL |
| ha/PLF | 6 | 222222 | 522.6 | 6.201 | 7.330 | 0.0070 | FAIL | FAIL |

ha/N2 per-update:

| iter | rlnCurrentResolution | healpix order | local | wall s |
|---|---|---|---|---|
| 4 | 9.063784 | 2 | no | 61.6 |
| 5 | 8.825263 | 2 | no | 47.1 |
| 6 | 8.825263 | 2 | no | 46.9 |
| 7 | 8.384000 | 3 | no | 83.8 |
| 8 | 8.179512 | 3 | no | 108.0 |
| 9 | 8.179512 | 3 | no | 106.2 |
| 10 | 8.179512 | 3 | no | 105.6 |
| 11 | 8.179512 | 3 | no | 105.1 |
| 12 | 7.799070 | 4 | yes | 52.5 |
| 13 | 7.984762 | 4 | yes | 57.5 |
| 14 | 7.799070 | 5 | yes | 90.1 |
| 15 | 7.984762 | 5 | yes | 90.1 |
| 16 | 7.984762 | 5 | yes | 87.1 |

ha/cont per-update:

| iter | rlnCurrentResolution | healpix order | local | wall s |
|---|---|---|---|---|
| 4 | 9.063784 | 2 | no | 48.5 |
| 5 | 8.825263 | 2 | no | 47.5 |
| 6 | 8.825263 | 2 | no | 47.6 |
| 7 | 8.384000 | 3 | no | 83.8 |
| 8 | 8.179512 | 3 | no | 107.8 |
| 9 | 8.179512 | 3 | no | 106.7 |
| 10 | 8.179512 | 3 | no | 107.9 |
| 11 | 8.179512 | 3 | no | 108.7 |
| 12 | 7.799070 | 4 | yes | 53.8 |
| 13 | 7.984762 | 4 | yes | 56.9 |
| 14 | 7.799070 | 5 | yes | 92.2 |
| 15 | 7.984762 | 5 | yes | 90.3 |
| 16 | 7.984762 | 5 | yes | 85.4 |

ha/PLF per-update (no D4L columns): see the table in §2 — it stops at it9 with 6.201 Å @0.143, 7.330 Å @0.5.
**0.5 FSC: ha/PLF 7.330 Å vs the native HA span 6.22–6.29 Å (N2 6.268, cont 6.255, trunk 6.246, FL 6.269) — 1.04–1.11 Å outside the span.**
0.143: ha/PLF 6.201 Å vs 4.777/4.773 Å native (+1.424 / +1.428 Å).

### RIB

Native N2 row: `| N2 | 25 | 2222222222233334445566777 | 1450.5 (suffix) | 3.785 | 4.813 | 0.5566 | +0.0050 | +0.0013 | +0.0002 | PASS | PASS |`
Native cont row: `| cont | 28 | 2222222222222233334445566777 | 1423.8 (suffix) | 3.782 | 4.814 | 0.5556 | +0.0018 | +0.0020 | -0.0008 | PASS | PASS |`
PLF row:        `| PLF | 17 | 22222222445556777 | 1351.7 (suffix) | 3.830 | 5.037 | 0.5308 | +0.0499 | +0.2251 | -0.0256 | FAIL | FAIL |`

| run | own updates | schedule | WALL_SECONDS | 0.143 | 0.5 | meanFSC | 0.10 | strict |
|---|---|---|---|---|---|---|---|---|
| rib/N2 (native) | 25 | 2222222222233334445566777 | 1450.5 | 3.785 | 4.813 | 0.5566 | PASS | PASS |
| rib/cont (native) | 25 | 2222222222222233334445566777 | 1423.8 | 3.782 | 4.814 | 0.5556 | PASS | PASS |
| rib/PLF | 17 | 22222222445556777 | 1351.7 | 3.830 | 5.037 | 0.5308 | FAIL | FAIL |

rib/N2 per-update:

| iter | rlnCurrentResolution | healpix order | local | wall s |
|---|---|---|---|---|
| 4 | 15.561290 | 2 | no | 56.8 |
| 5 | 14.618182 | 2 | no | 43.6 |
| 6 | 14.188235 | 2 | no | 43.6 |
| 7 | 13.400000 | 2 | no | 44.7 |
| 8 | 13.037838 | 2 | no | 44.6 |
| 9 | 13.037838 | 2 | no | 44.0 |
| 10 | 13.400000 | 2 | no | 43.0 |
| 11 | 13.037838 | 2 | no | 42.0 |
| 12 | 12.694737 | 2 | no | 41.4 |
| 13 | 12.694737 | 2 | no | 40.6 |
| 14 | 13.400000 | 2 | no | 39.4 |
| 15 | 9.458824 | 3 | no | 65.4 |
| 16 | 9.458824 | 3 | no | 70.9 |
| 17 | 9.276923 | 3 | no | 67.9 |
| 18 | 9.276923 | 3 | no | 67.4 |
| 19 | 8.463158 | 4 | yes | 41.4 |
| 20 | 8.317241 | 4 | yes | 42.8 |
| 21 | 8.317241 | 4 | yes | 42.4 |
| 22 | 7.780645 | 5 | yes | 43.4 |
| 23 | 7.780645 | 5 | yes | 47.5 |
| 24 | 7.657143 | 6 | yes | 52.9 |
| 25 | 7.657143 | 6 | yes | 52.4 |
| 26 | 7.537500 | 7 | yes | 79.4 |
| 27 | 7.537500 | 7 | yes | 78.9 |
| 28 | 7.537500 | 7 | yes | 78.3 |

rib/cont per-update:

| iter | rlnCurrentResolution | healpix order | local | wall s |
|---|---|---|---|---|
| 4 | 15.561290 | 2 | no | 55.2 |
| 5 | 14.618182 | 2 | no | 41.2 |
| 6 | 14.188235 | 2 | no | 41.3 |
| 7 | 13.400000 | 2 | no | 39.8 |
| 8 | 13.037838 | 2 | no | 41.2 |
| 9 | 13.037838 | 2 | no | 40.7 |
| 10 | 13.400000 | 2 | no | 40.3 |
| 11 | 13.037838 | 2 | no | 38.5 |
| 12 | 12.694737 | 2 | no | 40.3 |
| 13 | 12.694737 | 2 | no | 39.1 |
| 14 | 13.400000 | 2 | no | 39.3 |
| 15 | 9.458824 | 3 | no | 66.0 |
| 16 | 9.458824 | 3 | no | 68.5 |
| 17 | 9.276923 | 3 | no | 65.4 |
| 18 | 9.276923 | 3 | no | 67.8 |
| 19 | 8.463158 | 4 | yes | 41.4 |
| 20 | 8.317241 | 4 | yes | 41.6 |
| 21 | 8.317241 | 4 | yes | 43.0 |
| 22 | 7.780645 | 5 | yes | 41.9 |
| 23 | 7.780645 | 5 | yes | 46.4 |
| 24 | 7.657143 | 6 | yes | 53.1 |
| 25 | 7.657143 | 6 | yes | 51.2 |
| 26 | 7.537500 | 7 | yes | 79.0 |
| 27 | 7.537500 | 7 | yes | 79.5 |
| 28 | 7.537500 | 7 | yes | 80.1 |

rib/PLF per-update (no D4L columns): see §2.
**0.143 / 0.5: rib/PLF 3.830 / 5.037 Å vs rib/N2 3.785 / 4.813 Å and rib/cont 3.782 / 4.814 Å** — 0.045 Å coarser at 0.143, 0.223–0.224 Å coarser at 0.5; strict gate FAIL for PLF, PASS for both natives.

## 5. runmon

| run | samples | ac_online | power_w median/min/max | sm_mhz median/min/max |
|---|---|---|---|---|
| bg/R5 | 10 | 1 (all) | 24.13 / 1.42 / 29.94 | 2160 / 210 / 2160 |
| bg/R7 | 9 | 1 (all) | 18.90 / 1.40 / 29.92 | 2160 / 210 / 2160 |
| bg/PLF-2 | 11 | 1 (all) | 23.99 / 1.43 / 29.92 | 2160 / 210 / 2160 |
| ha/PLF | 51 | 1 (all) | 26.83 / 1.40 / 28.50 | 2145 / 210 / 2160 |
| rib/PLF | 131 | 1 (all) | 22.93 / 1.38 / 42.95 | 2160 / 210 / 2160 |

`ac_online` was 1 in every sample of every run (no AC-offline retry was needed). The min power/sm values are the idle first
sample before the kernels start; rib/PLF shows one 42.95 W peak above the 30 W cap (single 10 s sample).
