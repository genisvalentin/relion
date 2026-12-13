# D4 arm F: `--auto_resol_angles --auto_ignore_angles` as --continue forks from it003 (builds/D4M)

Build `builds/D4M` (source.sha 9acefb04, `sha256sum -c executables.sha256` OK in every arm's `exe_check.txt`).
Harness `src/wt/D4M/tests/d4p3_fork.sh` on wp/D4-mover. Commits: `3a0fde93` (cherry-pick of 1723f9f6, env fixture
selection) and `aeed985f` (`SCORE_LOCK=1`: scoring holds the bench lock). Launcher `run_fm.sh`. Every run took the bench
lock and `gpu_lock.sh` with GPU_LOCK_ALLOW_BUSY unset. Arms were timed and uninstrumented, with no RELION_* env in F.

**Plan change (user, mid-campaign):** run only arm F. BG M, MG, M-2 and MG-2 had already run (MG-2 was running when
the message arrived and was allowed to finish). They are reported below as **old mover design (D4M @ 9acefb04),
superseded**. HA/RIB M/MG were not run.

**Flags took effect (checked in bg/F/run.log before continuing).** The log block of iteration 4 reports `Resolution=
9.952 (no gain for 0 iter)` and `Changes in angles ... (no gain for 0 iter)`. Even so, `Angular step= 3.75` (order 3)
was in use, whereas the native trunk stays at 7.5 (order 2) until it009. The grid therefore stepped down at the restart
with both no-gain counters at 0, which only the auto flags permit.

## Results (wall = launcher WALL_SECONDS of the --continue suffix from it003; native = cont forks with D4P3g)

| specimen | run | updates (from it01) | last ckpt | schedule | suffix wall s | vs native cont | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 / Δ0.5 / ΔmFSC | 0.10 / strict vs trunk | vs ref Δ0.143 / Δ0.5 / ΔmFSC | 0.10 / strict vs ref |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| BG | native cnf-1/2 | 20 | it020 | 22222222334455566777 | 130.1 / 130.6 (mean 130.3) | — | 3.010 | 3.494 | 0.4973 | | | | |
| BG | F | 14 | it014 | 22233444556677 | 92.6 | −29.0% | 3.019 | 3.489 | 0.5004 | +0.0086 / −0.0049 / +0.0032 | PASS / PASS | +0.0092 / −0.0051 / +0.0034 | PASS / PASS |
| BG | F-2 | 14 | it014 | 22233444556677 | 97.6 | −25.1% | 3.017 | 3.488 | 0.5006 | +0.0063 / −0.0049 / +0.0033 | PASS / PASS | +0.0070 / −0.0052 / +0.0035 | PASS / PASS |
| HA | native cont | 16 | it016 | 2222223333344555 | 1235.4 | — | 4.773 | 6.255 | 0.0620 | +0.0053 / +0.0097 / −0.0011 | PASS / PASS | +0.0139 / +0.0328 / +0.0016 | PASS / FAIL |
| HA | F | 10 | it010 | 2223334455 | 835.8 | −32.3% | 4.775 | **6.434** | 0.0592 | +0.0074 / **+0.1881** / −0.0038 | **FAIL** / FAIL | +0.0160 / **+0.2112** / −0.0011 | **FAIL** / FAIL |
| RIB | native cont | 28 | it028 | 2222222222222233334445566777 | 1423.8 | — | 3.782 | 4.814 | 0.5556 | −0.0076 / +0.0216 / −0.0008 | PASS / FAIL | +0.0018 / +0.0020 / −0.0008 | PASS / PASS |
| RIB | F | 17 | it017 | 22233333344556677 | 1311.1 | −7.9% | 3.835 | **5.053** | 0.5272 | +0.0459 / **+0.2609** / −0.0293 | **FAIL** / FAIL | +0.0553 / **+0.2413** / −0.0292 | **FAIL** / FAIL |

HA: F's 0.5 crossing (6.434 Å) is **outside** the native span 6.22–6.29 Å.
**Second HA/RIB runs: not run.** F fails the 0.10 Å gate on both specimens (predeclared rule: quality AND wall).
BG F mean suffix wall 95.1 s = −27.0% vs native (strict PASS in both repeats, vs trunk and vs ref).

### Superseded: old mover design (BG only, D4M @ 9acefb04)

| run | updates | schedule | suffix wall s | vs native | 0.143 | 0.5 | meanFSC | gates vs trunk/ref |
|---|---|---|---|---|---|---|---|---|
| M | 14 | 22233444556677 | 100.7 | −22.7% | 3.017 | 3.489 | 0.5007 | PASS strict both |
| M-2 | 14 | same | 101.2 | −22.4% | 3.017 | 3.489 | 0.5007 | PASS strict both |
| MG | 14 | same | 102.6 | −21.3% | 3.017 | 3.489 | 0.5007 | PASS strict both |
| MG-2 | 14 | same | 101.6 | −22.1% | 3.017 | 3.489 | 0.5007 | PASS strict both |

Movers per update it6–it12: 18, 4, 0, 4, 1, 1, 1 (≤0.40% of 4501). Capped: 0. Unknown history: 0. Oversize (order 7):
it13 6, it14 1, final 1. Mover thread-s per update: 0.23–4.34 (it11 10% of 43.3 s). `d4m_traj_check`: 0 mismatches in
M, M-2, MG and MG-2. MG gate (`d4m_gate_check` matches the log): **off at every update** (req > fine from it4 onward,
because the auto flags already refine the grid). MG is therefore M plus gate evaluation only. Pass 3 never ran.
Relative to F/F-2, M/MG local E-step was ~+6 s (62 vs 54–57 s).

## E-step split (estep.py --from 4: global = order < 4, local = order ≥ 4; sums over timed updates ≥ it4)

| specimen | run | timed updates | E-step s | E global s (n) | E local s (n) | M s |
|---|---|---|---|---|---|---|
| BG | F | 11 | 64.4 | 10.1 (2) | 54.3 (9) | 7.1 |
| BG | F-2 | 11 | 66.9 | 10.3 (2) | 56.6 (9) | 7.6 |
| BG | native cnf-1 | 17 | 96.7 | 32.9 (7) | 63.9 (10) | 11.0 |
| BG | native cnf-2 | 17 | 97.0 | 32.9 (7) | 64.2 (10) | 11.0 |
| HA | F | 7 | 602.6 | 296.7 (3) | 305.9 (4) | 5.2 |
| HA | native cont | 13 | 1022.4 | 649.9 (8) | 372.5 (5) | 10.0 |
| RIB | F | 14 | 1114.3 | 579.2 (6) | 535.0 (8) | 25.8 |
| RIB | native cont | 25 | 1216.2 | 685.9 (15) | 530.3 (10) | 45.4 |

On RIB, F skips the long order-2 plateau (11 native updates at ~37–39 s E-step). It then spends 6 order-3 updates at
87–133 s E-step each (native order-3 updates: 63–66 s), so the global saving is only 107 s. On RIB F the order-3 phase
starts at resolution 17.2 Å, and it004 has a mean of 191 significant samples per particle (native it004 at order 2: 33.6).

## Per-iteration tables

`iteration_tables.md` (all runs; method of pass3c/iter_table.py; rows 0–3 = trunk; first own row includes restart
start-up). F rows:

BG F (F-2 in the file): it4–14 resolution 7.767, 7.767, 6.776, 6.635, 6.635, 4.825, 4.825, 4.615 ×4; orders 3,3,4,4,4,5,5,6,6,7,7;
wall 8.1, 6.3, 5.0, 5.5, 5.5, 6.6, 6.4, 6.9, 7.1, 9.9, 9.9; final 3.747 Å, 15.1 s.

| HA F iteration | FSC res Å | order | wall s |   | RIB F iteration | FSC res Å | order | wall s |
|---|---|---|---|---|---|---|---|---|
| 4 | 8.599 | 3 | 105.4 | | 4 | 12.369 | 3 | 140.4 |
| 5 | 8.180 | 3 | 101.2 | | 5 | 10.720 | 3 | 91.8 |
| 6 | 8.180 | 3 | 97.0 | | 6 | 10.264 | 3 | 90.6 |
| 7 | 7.799 | 4 | 59.9 | | 7 | 9.845 | 3 | 89.3 |
| 8 | 7.985 | 4 | 59.7 | | 8 | 9.648 | 3 | 94.2 |
| 9 | 7.985 | 5 | 99.2 | | 9 | 9.648 | 3 | 93.1 |
| 10 | 7.985 | 5 | 91.3 | | 10 | 8.463 | 4 | 55.6 |
| final (11) | 6.097 | 5 | 221.6 | | 11 | 8.463 | 4 | 56.1 |
| | | | | | 12 | 8.176 | 5 | 59.2 |
| | | | | | 13 | 8.176 | 5 | 61.4 |
| | | | | | 14 | 7.781 | 6 | 67.6 |
| | | | | | 15 | 7.781 | 6 | 68.3 |
| | | | | | 16 | 7.781 | 7 | 95.4 |
| | | | | | 17 | 7.781 | 7 | 93.5 |
| | | | | | final (18) | 4.551 | 7 | 154.1 |

D4M/D4P3 log lines: none in F runs (no env set). All lines are in `{bg,ha,rib}/d4_lines.txt`.

## Anomalies

- The other agent's I56 campaign ran between our arms and did its own scoring outside the lock. Load at the start of each of our runs (`HOST_LOADAVG` / TOP_CPU):
  bg/F 1.35 (idle), bg/M 0.98, bg/MG 5.87 (python3 757%), bg/F-2 10.51 (relion_postprocess 96%), bg/M-2 10.24, bg/MG-2 9.86,
  ha/F 11.94 (3× relion_postprocess ~40%), rib/F 7.80 (3× relion_postprocess ~55%). BG F-2 (+5.0 s vs F) was the run
  started under load. HA/RIB F wall may be inflated by the same load.
- Our scoring was serialised under the bench lock (`SCORE_LOCK=1`), except bg/F, which scored unlocked before that commit.
- RIB trunk suffix (1740.8 s) is +22% vs cont. This is the known pass3c anomaly, so wall is compared to cont.
- The harness rows (`*/harness_rows.md`) give update counts and schedules only from it003, because the prefix maps were deleted in
  earlier cleanups. `summary.md` (fm_summary.py) counts from it01 using sampling.star.
- /opt is at 97% (60 GB free) after cleanup. The growth is not from this campaign.

## Files (runs/D4/fm/)

`REPORT.md`, `iteration_tables.md`, `run_fm.sh`, `fm_summary.py`, `fm_analyze.sh`, `cleanup.sh` (+`deleted_files.txt`,
per-iteration maps of all fm runs removed; stars, final maps, run/pp kept), `chain{1,2,3}.out`.
Per specimen `{bg,ha,rib}/`: `summary.md`, `iteration_tables.md`, `estep.md`, `d4_lines.txt`, `d4_checks.md` (bg),
`harness_rows.md`, and arm dirs `F[-2]`, plus the superseded `M[-2]` and `MG[-2]` in bg.
