---
type: "experiment"
id: "EXP-D4-JUMPERS"
title: "D4 jumpers (offline): per-update pose-jump fractions and pose noise of every strategy run on BG, HA and RIB"
issues: ["[[D4]]"]
kind: "comparison"
test_layer: "L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "n/a (measurement only; no run, no gate)"
performance_verdict: "n/a (offline analysis, no wall measurement)"
provenance: "measured"
harness_shas: []
artifact_paths: ["runs/D4/jumpers"]
---

# D4 jumpers (offline): per-update pose-jump fractions and pose noise of every strategy run on BG, HA and RIB

**Issues:** [[D4]]

## Purpose

Offline measurement, from the saved per-iteration STARs, of how much each D4 strategy arm's
particles still move between updates at its last global update, and of how much of the
"wrong pose" population at the end of the run that statistic captures. No refinement, no GPU,
nothing written in any run directory. This is the measurement named as the next step in
[[EXP-D4-STRATEGY-REPORTS]] ("jumper-fraction exit criterion, offline from the saved STARs")
and it uses the same `Δθ > 30°` large-jump definition as [[EXP-D4-TRACE]].

Driver: `runs/D4/jumpers/jumpers.py` (stdlib + NumPy, vectorised); reader and angular metric
are the read-only `tools/starfile_np.py` and `tools/euler_sym.py`. Output tables and figures:
`runs/D4/jumpers/{bg,ha,rib}/`, indexed by its `README.md`. Figures copied to
`Experiments/assets/D4-jumpers/`.

**Run set (snapshot).** Every label in `runs/D4/reports/{bg,ha,rib}/compare.json` that
`reports/_make_compare.sh` maps to a path, re-measured 2026-11-28 12:05 UTC: 31 BG,
17 HA, 16 RIB runs, 64 in total. This is the `compare.md` set plus the global-only arms
`GO` and `GOF` on all three specimens and `native-trunk3` on HA and RIB (BG has no
`native-trunk3`). `GO`/`GOF` never enter local search, so their `g` is the last update
and their `W30_g` equals the final W30; their per-update and per-stage numbers are in
`runs/D4/jumpers/<sp>/summary.md`.

A run whose directory has no `run_itNNN_data.star` would be listed under "Runs skipped" in
the specimen's `summary.md`; none was.


## Definitions

- **d_k** — symmetry-aware angular distance, the geodesic angle of `E1^T (L E2 R)` minimised
  over the point-group operators (BG D2, HA C3, RIB C1), between a particle's pose at
  iteration k-1 and at k. Particles matched by `rlnImageName`.
- **J30 / J10** — fraction of particles with d_k > 30° / > 10°; **d_med** — median d_k.
- **W30 / W10** — fraction of particles > 30° / > 10° from the *same particle's* pose in the
  native reference **final** iteration: BG `native-cnf1` (`pass3b/bg2/cnf-1`, it020 — the
  `compare.md` reference; BG has no `native-cont` label), HA/RIB `native-cont`
  (`pass3c/{ha,rib}/cont`, it016 / it028).
- **g** — last global update: last iteration with `local = no` before local search starts;
  runs that never go local use their final iteration. `res_g`, `order`, `local` and the
  specimen's `pmax` come from the same run's `refine_report.py table` JSON. For the
  global-only arms `GO`/`GOF`, `g` is therefore the last update and `W30_g` is the final W30.
- **stillJumping / stableWrong** — of the particles > 30° from native at g (the W30 set):
  the fraction still jumping at g (d_g > 30°) and the fraction stable-but-wrong at g
  (d_g ≤ 10°); the remainder (10–30°) is "other".
- **endW10←gW30** — of the particles > 10° from native at the run's END, the fraction that
  were already > 30° wrong at g.
- **d05** — the run's final Δ0.5 Å from `reports/<sp>/compare.md` (positive = worse than the
  native reference).
- Symmetry is read from each run's own `--sym` (the symlinked prefix iterations of a fork
  carry the origin's command line). All 64 runs matched their specimen's group.

## Consistency check against [[EXP-D4-TRACE]]

The native trajectories reproduce the earlier trace within its own scatter (different run
directories): BG `d>30°` 49.0% (it02) / 29.3% (it03) / 2.0% (it04) here vs 43% / 25% / 1.8%
in the trace; HA at its last global update 6.5% here vs 5.8–6.9% at order 3 in the trace;
RIB at its last global update 1.7% vs 1.5–2.3% at order 3.

## BG — beta-galactosidase (D2, N = 4501)

Per-run summary:

| label         | g   | res_g (Å) | J30_g | J10_g | W30_g | stillJumping_g | stableWrong_g | pmax_g | nsig_g | final W10 | final W30 | d05 (Å) | endW10←gW30 |
| ------------- | --- | --------- | ----- | ----- | ----- | -------------- | ------------- | ------ | ------ | --------- | --------- | ------- | ----------- |
| native-cnf1   | 10  | 7.58      | 0.0%  | 0.2%  | 0.0%  | —              | —             | 0.945  | 2.0    | 0.0%      | 0.0%      | +0.0000 | —           |
| native-trunk  | 10  | 7.58      | 0.0%  | 0.2%  | 0.0%  | —              | —             | 0.944  | 2.0    | 0.0%      | 0.0%      | -0.0005 | —           |
| native-cnf2   | 10  | 7.58      | 0.0%  | 0.2%  | 0.0%  | —              | —             | 0.944  | 2.0    | 0.0%      | 0.0%      | +0.0000 | —           |
| N2            | 10  | 7.58      | 0.0%  | 0.2%  | 0.0%  | —              | —             | 0.944  | 2.0    | 0.0%      | 0.0%      | +0.0001 | —           |
| p3g           | 8   | 7.08      | 0.0%  | 0.2%  | 0.1%  | 0.0%           | 100.0%        | 0.951  | 3.0    | 0.1%      | 0.1%      | -0.0062 | 60.0%       |
| p3g-2         | 8   | 7.08      | 0.0%  | 0.2%  | 0.1%  | 0.0%           | 100.0%        | 0.951  | 3.0    | 0.1%      | 0.1%      | -0.0066 | 60.0%       |
| p3f           | 8   | 7.08      | 0.0%  | 0.2%  | 0.1%  | 0.0%           | 100.0%        | 0.951  | 3.0    | 0.1%      | 0.1%      | -0.0038 | 50.0%       |
| p3f-2         | 8   | 7.08      | 0.0%  | 0.2%  | 0.1%  | 0.0%           | 100.0%        | 0.951  | 3.0    | 0.1%      | 0.1%      | -0.0041 | 50.0%       |
| F             | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0054 | 61.1%       |
| F-2           | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0054 | 61.1%       |
| M             | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0045 | 68.8%       |
| M-2           | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0045 | 68.8%       |
| MG            | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0044 | 68.8%       |
| MG-2          | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0048 | 68.8%       |
| M2            | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0067 | 64.7%       |
| M2-2          | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0064 | 64.7%       |
| MG2           | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0067 | 64.7%       |
| MG2-2         | 5   | 7.77      | 0.3%  | 0.5%  | 0.3%  | 25.0%          | 75.0%         | 0.986  | 2.0    | 0.4%      | 0.2%      | -0.0066 | 64.7%       |
| FL            | 10  | 7.58      | 0.0%  | 0.2%  | 0.0%  | —              | —             | 0.944  | 2.0    | 0.0%      | 0.0%      | -0.0062 | —           |
| FL-2          | 10  | 7.58      | 0.0%  | 0.2%  | 0.0%  | —              | —             | 0.944  | 2.0    | 0.0%      | 0.0%      | -0.0061 | —           |
| PL            | 14  | 7.58      | 0.6%  | 1.8%  | 0.4%  | 81.2%          | 0.0%          | 0.914  | 10.0   | 0.5%      | 0.3%      | +0.0013 | 72.7%       |
| PLF           | 8   | 7.58      | 0.8%  | 2.0%  | 0.6%  | 72.4%          | 24.1%         | 0.931  | 10.0   | 1.2%      | 0.7%      | -0.0038 | 52.7%       |
| PLF-2         | 8   | 7.58      | 0.8%  | 2.0%  | 0.6%  | 72.4%          | 24.1%         | 0.931  | 10.0   | 1.2%      | 0.7%      | -0.0039 | 52.7%       |
| PLF-3         | 8   | 7.58      | 0.8%  | 2.0%  | 0.6%  | 72.4%          | 24.1%         | 0.931  | 10.0   | 1.2%      | 0.7%      | -0.0037 | 52.7%       |
| R5            | 8   | 7.58      | 0.8%  | 2.0%  | 0.6%  | 72.4%          | 24.1%         | 0.931  | 10.0   | 1.2%      | 0.7%      | -0.0043 | 52.7%       |
| R7            | 8   | 7.58      | 0.8%  | 2.0%  | 0.6%  | 72.4%          | 24.1%         | 0.931  | 10.0   | 1.2%      | 0.7%      | -0.0041 | 52.7%       |
| FP3           | 7   | 7.08      | 0.0%  | 0.1%  | 0.1%  | 16.7%          | 83.3%         | 1.000  | 1.0    | 0.2%      | 0.1%      | -0.0077 | 60.0%       |
| FP3-2         | 7   | 7.08      | 0.0%  | 0.1%  | 0.1%  | 16.7%          | 83.3%         | 1.000  | 1.0    | 0.2%      | 0.1%      | -0.0076 | 60.0%       |
| native-trunk2 | 10  | 7.58      | 0.0%  | 0.2%  | 0.0%  | —              | —             | 0.944  | 2.0    | 0.0%      | 0.0%      | -0.0002 | —           |
| GO            | 22  | 7.08      | 0.5%  | 1.7%  | 0.4%  | 70.6%          | 29.4%         | 0.555  | 15.0   | 0.9%      | 0.4%      | +0.3445 | 43.6%       |
| GOF           | 14  | 7.08      | 0.6%  | 1.8%  | 0.4%  | 66.7%          | 11.1%         | 0.548  | 15.0   | 1.1%      | 0.4%      | +0.3432 | 36.7%       |

W30 set at the last global update g — counts and split:

| label | g | n | n W30_g | stillJumping | stableWrong | other (10–30°) | n end>10° | endW10←gW30 |
|---|---|---|---|---|---|---|---|---|
| native-cnf1 | 10 | 4501 | 0 | 0 (—) | 0 (—) | 0 (—) | 0 | — |
| native-trunk | 10 | 4501 | 0 | 0 (—) | 0 (—) | 0 (—) | 0 | — |
| native-cnf2 | 10 | 4501 | 0 | 0 (—) | 0 (—) | 0 (—) | 0 | — |
| N2 | 10 | 4501 | 0 | 0 (—) | 0 (—) | 0 (—) | 0 | — |
| p3g | 8 | 4501 | 3 | 0 (0.0%) | 3 (100.0%) | 0 (0.0%) | 5 | 60.0% |
| p3g-2 | 8 | 4501 | 3 | 0 (0.0%) | 3 (100.0%) | 0 (0.0%) | 5 | 60.0% |
| p3f | 8 | 4501 | 3 | 0 (0.0%) | 3 (100.0%) | 0 (0.0%) | 6 | 50.0% |
| p3f-2 | 8 | 4501 | 3 | 0 (0.0%) | 3 (100.0%) | 0 (0.0%) | 6 | 50.0% |
| F | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 18 | 61.1% |
| F-2 | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 18 | 61.1% |
| M | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 16 | 68.8% |
| M-2 | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 16 | 68.8% |
| MG | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 16 | 68.8% |
| MG-2 | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 16 | 68.8% |
| M2 | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 17 | 64.7% |
| M2-2 | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 17 | 64.7% |
| MG2 | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 17 | 64.7% |
| MG2-2 | 5 | 4501 | 12 | 3 (25.0%) | 9 (75.0%) | 0 (0.0%) | 17 | 64.7% |
| FL | 10 | 4501 | 0 | 0 (—) | 0 (—) | 0 (—) | 0 | — |
| FL-2 | 10 | 4501 | 0 | 0 (—) | 0 (—) | 0 (—) | 0 | — |
| PL | 14 | 4501 | 16 | 13 (81.2%) | 0 (0.0%) | 3 (18.8%) | 22 | 72.7% |
| PLF | 8 | 4501 | 29 | 21 (72.4%) | 7 (24.1%) | 1 (3.4%) | 55 | 52.7% |
| PLF-2 | 8 | 4501 | 29 | 21 (72.4%) | 7 (24.1%) | 1 (3.4%) | 55 | 52.7% |
| PLF-3 | 8 | 4501 | 29 | 21 (72.4%) | 7 (24.1%) | 1 (3.4%) | 55 | 52.7% |
| R5 | 8 | 4501 | 29 | 21 (72.4%) | 7 (24.1%) | 1 (3.4%) | 55 | 52.7% |
| R7 | 8 | 4501 | 29 | 21 (72.4%) | 7 (24.1%) | 1 (3.4%) | 55 | 52.7% |
| FP3 | 7 | 4501 | 6 | 1 (16.7%) | 5 (83.3%) | 0 (0.0%) | 10 | 60.0% |
| FP3-2 | 7 | 4501 | 6 | 1 (16.7%) | 5 (83.3%) | 0 (0.0%) | 10 | 60.0% |
| native-trunk2 | 10 | 4501 | 0 | 0 (—) | 0 (—) | 0 (—) | 0 | — |
| GO | 22 | 4501 | 17 | 12 (70.6%) | 5 (29.4%) | 0 (0.0%) | 39 | 43.6% |
| GOF | 14 | 4501 | 18 | 12 (66.7%) | 2 (11.1%) | 4 (22.2%) | 49 | 36.7% |

Native floor (init / repeats vs `native-cnf1`):

| label | g | J30_g | W30_g | final W10 | final W30 | d05 (Å) |
|---|---|---|---|---|---|---|
| native-cnf1 | 10 | 0.0% | 0.0% | 0.0% | 0.0% | +0.0000 |
| native-trunk | 10 | 0.0% | 0.0% | 0.0% | 0.0% | -0.0005 |
| native-cnf2 | 10 | 0.0% | 0.0% | 0.0% | 0.0% | +0.0000 |
| N2 | 10 | 0.0% | 0.0% | 0.0% | 0.0% | +0.0001 |
| native-trunk2 | 10 | 0.0% | 0.0% | 0.0% | 0.0% | -0.0002 |

Spearman correlations across the 31 BG runs (rank permutation test, 20 000 draws):

| x | y | Spearman rho | n | permutation p (20k) |
|---|---|---|---|---|
| J30_g | d05 | +0.211 | 31 | 0.2547 |
| J30_g | final_W10 | +0.952 | 31 | 0.0000 |
| W30_g | d05 | +0.083 | 31 | 0.6585 |
| W30_g | final_W10 | +0.984 | 31 | 0.0000 |
| stable_wrong | d05 | -0.600 | 24 | 0.0022 |
| stable_wrong | final_W10 | -0.926 | 24 | 0.0000 |
| J30_g | W30_g | +0.968 | 31 | 0.0000 |

GO / GOF — pose noise at the first update of each stage
(both never enter local search, so `g` is the last update and `W30_g` is the final W30):

| label | stage | first it | res (Å) | J30 | W30 | pmax | nsig |
|---|---|---|---|---|---|---|---|
| GO | 2 | 3 | 9.95 | 29.3% | 2.2% | 0.317 | 8.0 |
| GO | 3 | 9 | 7.77 | 0.7% | 0.2% | 0.758 | 6.0 |
| GO | 4 | 12 | 7.58 | 0.6% | 0.3% | 0.785 | 10.0 |
| GO | 5 | 15 | 7.08 | 0.6% | 0.2% | 0.741 | 14.0 |
| GO | 6 | 19 | 6.92 | 0.9% | 0.2% | 0.493 | 15.0 |
| GOF | 2 | 3 | 9.95 | 29.3% | 2.2% | 0.317 | 8.0 |
| GOF | 3 | 4 | 8.17 | 1.8% | 0.7% | 0.724 | 4.0 |
| GOF | 4 | 7 | 7.58 | 0.6% | 0.5% | 0.795 | 10.0 |
| GOF | 5 | 9 | 7.08 | 0.8% | 0.3% | 0.745 | 13.0 |
| GOF | 6 | 11 | 6.92 | 0.6% | 0.4% | 0.512 | 15.0 |

Full per-update `J30` / `W30` / `pmax` / `nsig` for every update of `GO` and `GOF`:
`runs/D4/jumpers/bg/summary.md`, `bg/GO.csv`, `bg/GOF.csv`.

![[bg_j30_vs_update.svg]]

![[bg_w30_vs_update.svg]]

![[bg_j30_vs_resolution.svg]]

![[bg_pmax_vs_resolution.svg]]

## HA — haemagglutinin 50k (C3, N = 50000)

Per-run summary:

| label         | g   | res_g (Å) | J30_g | J10_g | W30_g | stillJumping_g | stableWrong_g | pmax_g | nsig_g | final W10 | final W30 | d05 (Å) | endW10←gW30 |
| ------------- | --- | --------- | ----- | ----- | ----- | -------------- | ------------- | ------ | ------ | --------- | --------- | ------- | ----------- |
| native-cont   | 11  | 8.18      | 6.5%  | 11.6% | 0.0%  | 0.0%           | 0.0%          | 0.759  | 3.0    | 0.0%      | 0.0%      | +0.0000 | —           |
| native-trunk  | 11  | 8.18      | 6.6%  | 11.6% | 1.1%  | 48.1%          | 45.0%         | 0.759  | 3.0    | 1.8%      | 1.1%      | -0.0097 | 60.9%       |
| N2            | 11  | 8.18      | 6.5%  | 11.6% | 0.8%  | 48.2%          | 44.3%         | 0.758  | 3.0    | 1.3%      | 0.8%      | +0.0121 | 60.6%       |
| p3g           | 11  | 7.98      | 6.7%  | 12.0% | 9.2%  | 33.1%          | 59.7%         | 0.539  | 3.0    | 13.8%     | 9.2%      | +0.1079 | 66.6%       |
| p3f           | 11  | 7.98      | 6.7%  | 11.9% | 9.2%  | 32.8%          | 60.1%         | 0.539  | 3.0    | 13.8%     | 9.2%      | +0.1316 | 66.6%       |
| F             | 6   | 8.18      | 8.6%  | 15.1% | 14.8% | 23.3%          | 68.7%         | 0.681  | 4.0    | 22.0%     | 14.9%     | +0.1784 | 67.5%       |
| M2            | 6   | 8.18      | 8.6%  | 15.0% | 14.8% | 23.3%          | 68.8%         | 0.681  | 4.0    | 21.5%     | 14.5%     | +0.1509 | 65.0%       |
| MG2           | 6   | 8.18      | 8.6%  | 15.1% | 14.8% | 23.3%          | 68.8%         | 0.681  | 4.0    | 21.5%     | 14.5%     | +0.1516 | 65.0%       |
| FL            | 11  | 8.18      | 6.5%  | 11.6% | 0.8%  | 48.2%          | 44.3%         | 0.758  | 3.0    | 1.3%      | 0.8%      | +0.0131 | 60.7%       |
| PL            | 13  | 8.38      | 14.6% | 27.0% | 24.7% | 42.0%          | 46.0%         | 0.434  | 7.0    | 33.7%     | 24.7%     | +0.6020 | 73.3%       |
| PLF           | 9   | 8.38      | 18.3% | 31.4% | 24.0% | 52.0%          | 36.8%         | 0.442  | 7.0    | 36.9%     | 24.0%     | +1.0748 | 65.0%       |
| PLF-b         | 8   | 8.18      | 15.0% | 26.0% | 20.9% | 41.7%          | 46.4%         | 0.405  | 7.0    | 30.9%     | 20.9%     | +0.3752 | 67.5%       |
| FP3           | 6   | 7.98      | 8.5%  | 14.6% | 14.9% | 23.3%          | 68.3%         | 0.425  | 4.0    | 22.3%     | 14.9%     | +0.1029 | 66.9%       |
| native-trunk2 | 11  | 8.18      | 6.6%  | 11.6% | 1.1%  | 47.0%          | 45.4%         | 0.758  | 3.0    | 1.9%      | 1.2%      | -0.0201 | 60.1%       |
| GO            | 14  | 8.38      | 13.6% | 25.4% | 22.2% | 30.6%          | 55.6%         | 0.427  | 7.0    | 34.7%     | 22.2%     | +0.7106 | 64.0%       |
| GOF           | 9   | 8.38      | 18.3% | 31.4% | 24.0% | 52.1%          | 36.8%         | 0.443  | 7.0    | 36.9%     | 24.0%     | +0.7482 | 65.0%       |
| native-trunk3 | 11  | 8.18      | 6.5%  | 11.6% | 1.5%  | 46.0%          | 45.7%         | 0.760  | 3.0    | 2.4%      | 1.5%      | -0.0296 | 61.6%       |

W30 set at the last global update g — counts and split:

| label         | g   | n     | n W30_g | stillJumping | stableWrong  | other (10–30°) | n end>10° | endW10←gW30 |
| ------------- | --- | ----- | ------- | ------------ | ------------ | -------------- | --------- | ----------- |
| native-cont   | 11  | 50000 | 1       | 0 (0.0%)     | 0 (0.0%)     | 1 (100.0%)     | 0         | —           |
| native-trunk  | 11  | 50000 | 536     | 258 (48.1%)  | 241 (45.0%)  | 37 (6.9%)      | 878       | 60.9%       |
| N2            | 11  | 50000 | 384     | 185 (48.2%)  | 170 (44.3%)  | 29 (7.6%)      | 632       | 60.6%       |
| p3g           | 11  | 50000 | 4589    | 1517 (33.1%) | 2740 (59.7%) | 332 (7.2%)     | 6888      | 66.6%       |
| p3f           | 11  | 50000 | 4596    | 1506 (32.8%) | 2761 (60.1%) | 329 (7.2%)     | 6902      | 66.6%       |
| F             | 6   | 50000 | 7411    | 1725 (23.3%) | 5095 (68.7%) | 591 (8.0%)     | 10979     | 67.5%       |
| M2            | 6   | 50000 | 7413    | 1727 (23.3%) | 5097 (68.8%) | 589 (7.9%)     | 10761     | 65.0%       |
| MG2           | 6   | 50000 | 7412    | 1725 (23.3%) | 5096 (68.8%) | 591 (8.0%)     | 10759     | 65.0%       |
| FL            | 11  | 50000 | 384     | 185 (48.2%)  | 170 (44.3%)  | 29 (7.6%)      | 631       | 60.7%       |
| PL            | 13  | 50000 | 12372   | 5200 (42.0%) | 5691 (46.0%) | 1481 (12.0%)   | 16854     | 73.3%       |
| PLF           | 9   | 50000 | 11993   | 6235 (52.0%) | 4412 (36.8%) | 1346 (11.2%)   | 18438     | 65.0%       |
| PLF-b         | 8   | 50000 | 10432   | 4348 (41.7%) | 4839 (46.4%) | 1245 (11.9%)   | 15456     | 67.5%       |
| FP3           | 6   | 50000 | 7456    | 1740 (23.3%) | 5091 (68.3%) | 625 (8.4%)     | 11147     | 66.9%       |
| native-trunk2 | 11  | 50000 | 575     | 270 (47.0%)  | 261 (45.4%)  | 44 (7.7%)      | 955       | 60.1%       |
| GO            | 14  | 50000 | 11120   | 3404 (30.6%) | 6186 (55.6%) | 1530 (13.8%)   | 17370     | 64.0%       |
| GOF           | 9   | 50000 | 12005   | 6260 (52.1%) | 4416 (36.8%) | 1329 (11.1%)   | 18465     | 65.0%       |
| native-trunk3 | 11  | 50000 | 726     | 334 (46.0%)  | 332 (45.7%)  | 60 (8.3%)      | 1175      | 61.6%       |

Native floor (init / repeats vs `native-cont`):

| label | g | J30_g | W30_g | final W10 | final W30 | d05 (Å) |
|---|---|---|---|---|---|---|
| native-cont | 11 | 6.5% | 0.0% | 0.0% | 0.0% | +0.0000 |
| native-trunk | 11 | 6.6% | 1.1% | 1.8% | 1.1% | -0.0097 |
| N2 | 11 | 6.5% | 0.8% | 1.3% | 0.8% | +0.0121 |
| native-trunk2 | 11 | 6.6% | 1.1% | 1.9% | 1.2% | -0.0201 |
| native-trunk3 | 11 | 6.5% | 1.5% | 2.4% | 1.5% | -0.0296 |

Spearman correlations across the 17 HA runs (rank permutation test, 20 000 draws):

| x | y | Spearman rho | n | permutation p (20k) |
|---|---|---|---|---|
| J30_g | d05 | +0.926 | 17 | 0.0000 |
| J30_g | final_W10 | +0.928 | 17 | 0.0000 |
| W30_g | d05 | +0.860 | 17 | 0.0001 |
| W30_g | final_W10 | +0.977 | 17 | 0.0000 |
| stable_wrong | d05 | +0.141 | 17 | 0.5794 |
| stable_wrong | final_W10 | +0.224 | 17 | 0.3765 |
| J30_g | W30_g | +0.915 | 17 | 0.0000 |

GO / GOF — pose noise at the first update of each stage
(both never enter local search, so `g` is the last update and `W30_g` is the final W30):

| label | stage | first it | res (Å) | J30 | W30 | pmax | nsig |
|---|---|---|---|---|---|---|---|
| GO | 2 | 3 | 9.86 | 41.0% | 36.2% | 0.221 | 15.0 |
| GO | 3 | 7 | 8.60 | 16.0% | 20.7% | 0.512 | 6.0 |
| GO | 4 | 10 | 8.18 | 13.6% | 20.2% | 0.340 | 7.0 |
| GOF | 2 | 3 | 9.86 | 41.0% | 36.2% | 0.221 | 15.0 |
| GOF | 3 | 4 | 8.83 | 19.0% | 26.4% | 0.278 | 6.0 |
| GOF | 4 | 7 | 8.18 | 16.4% | 21.8% | 0.314 | 7.0 |

Full per-update `J30` / `W30` / `pmax` / `nsig` for every update of `GO` and `GOF`:
`runs/D4/jumpers/ha/summary.md`, `ha/GO.csv`, `ha/GOF.csv`.

![[ha_j30_vs_update.svg]]

![[ha_w30_vs_update.svg]]

![[ha_j30_vs_resolution.svg]]

![[ha_pmax_vs_resolution.svg]]

## RIB — ribosome 30k (C1, N = 30000)

Per-run summary:

| label | g | res_g (Å) | J30_g | J10_g | W30_g | stillJumping_g | stableWrong_g | pmax_g | nsig_g | final W10 | final W30 | d05 (Å) | endW10←gW30 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| native-cont | 18 | 9.28 | 1.7% | 2.3% | 0.0% | — | — | 0.955 | 3.0 | 0.0% | 0.0% | +0.0000 | — |
| native-trunk | 18 | 9.28 | 1.7% | 2.3% | 1.5% | 32.6% | 63.7% | 0.954 | 3.0 | 1.8% | 1.5% | -0.0216 | 81.3% |
| N2 | 18 | 9.28 | 1.7% | 2.3% | 1.2% | 39.7% | 57.6% | 0.955 | 3.0 | 1.5% | 1.3% | -0.0007 | 81.2% |
| p3g | 15 | 8.46 | 2.3% | 2.8% | 6.9% | 25.1% | 71.6% | 0.956 | 4.0 | 8.3% | 6.9% | +0.1774 | 83.7% |
| p3f | 18 | 8.46 | 1.9% | 2.3% | 5.8% | 23.0% | 74.3% | 0.967 | 4.0 | 6.9% | 5.9% | -0.0026 | 85.1% |
| F | 9 | 9.65 | 3.5% | 4.6% | 10.8% | 26.1% | 69.4% | 0.992 | 2.0 | 12.9% | 10.7% | +0.2393 | 83.1% |
| M2 | 9 | 9.65 | 3.4% | 4.5% | 10.8% | 26.0% | 69.6% | 0.992 | 2.0 | 12.7% | 10.4% | +0.2375 | 83.1% |
| MG2 | 9 | 9.10 | 3.8% | 4.8% | 10.9% | 28.6% | 66.9% | 1.000 | 2.0 | 13.0% | 10.8% | +0.2320 | 82.4% |
| FL | 18 | 9.28 | 1.7% | 2.3% | 1.2% | 39.7% | 57.6% | 0.955 | 3.0 | 1.5% | 1.3% | -0.0067 | 81.2% |
| PL | 21 | 9.10 | 2.2% | 6.1% | 4.0% | 38.7% | 47.9% | 0.956 | 10.0 | 5.3% | 4.1% | +0.0075 | 76.7% |
| PLF | 11 | 9.28 | 3.0% | 7.1% | 8.2% | 28.1% | 58.4% | 0.941 | 14.0 | 10.4% | 8.2% | +0.2231 | 79.1% |
| FP3 | 7 | 9.28 | 4.7% | 6.3% | 11.6% | 31.5% | 62.6% | 0.995 | 2.0 | 14.2% | 11.5% | +0.2915 | 82.0% |
| native-trunk2 | 18 | 9.28 | 1.7% | 2.3% | 1.8% | 33.4% | 63.8% | 0.954 | 3.0 | 2.1% | 1.8% | -0.0104 | 85.1% |
| GO | 32 | 8.46 | 2.2% | 5.7% | 5.0% | 32.1% | 55.2% | 0.312 | 20.0 | 7.3% | 5.0% | +1.3940 | 68.8% |
| GOF | 15 | 8.61 | 4.0% | 8.1% | 10.1% | 32.3% | 53.7% | 0.295 | 12.0 | 13.9% | 10.1% | +1.6119 | 72.6% |
| native-trunk3 | 18 | 9.28 | 1.7% | 2.2% | 1.7% | 31.6% | 66.2% | 0.953 | 3.0 | 2.0% | 1.7% | -0.0123 | 84.4% |

W30 set at the last global update g — counts and split:

| label | g | n | n W30_g | stillJumping | stableWrong | other (10–30°) | n end>10° | endW10←gW30 |
|---|---|---|---|---|---|---|---|---|
| native-cont | 18 | 30000 | 0 | 0 (—) | 0 (—) | 0 (—) | 0 | — |
| native-trunk | 18 | 30000 | 438 | 143 (32.6%) | 279 (63.7%) | 16 (3.7%) | 539 | 81.3% |
| N2 | 18 | 30000 | 375 | 149 (39.7%) | 216 (57.6%) | 10 (2.7%) | 462 | 81.2% |
| p3g | 15 | 30000 | 2084 | 524 (25.1%) | 1493 (71.6%) | 67 (3.2%) | 2489 | 83.7% |
| p3f | 18 | 30000 | 1753 | 403 (23.0%) | 1302 (74.3%) | 48 (2.7%) | 2060 | 85.1% |
| F | 9 | 30000 | 3229 | 843 (26.1%) | 2241 (69.4%) | 145 (4.5%) | 3884 | 83.1% |
| M2 | 9 | 30000 | 3231 | 839 (26.0%) | 2248 (69.6%) | 144 (4.5%) | 3813 | 83.1% |
| MG2 | 9 | 30000 | 3284 | 939 (28.6%) | 2197 (66.9%) | 148 (4.5%) | 3894 | 82.4% |
| FL | 18 | 30000 | 375 | 149 (39.7%) | 216 (57.6%) | 10 (2.7%) | 462 | 81.2% |
| PL | 21 | 30000 | 1215 | 470 (38.7%) | 582 (47.9%) | 163 (13.4%) | 1585 | 76.7% |
| PLF | 11 | 30000 | 2471 | 694 (28.1%) | 1442 (58.4%) | 335 (13.6%) | 3123 | 79.1% |
| FP3 | 7 | 30000 | 3487 | 1099 (31.5%) | 2183 (62.6%) | 205 (5.9%) | 4250 | 82.0% |
| native-trunk2 | 18 | 30000 | 527 | 176 (33.4%) | 336 (63.8%) | 15 (2.8%) | 619 | 85.1% |
| GO | 32 | 30000 | 1501 | 482 (32.1%) | 829 (55.2%) | 190 (12.7%) | 2183 | 68.8% |
| GOF | 15 | 30000 | 3016 | 973 (32.3%) | 1620 (53.7%) | 423 (14.0%) | 4155 | 72.6% |
| native-trunk3 | 18 | 30000 | 503 | 159 (31.6%) | 333 (66.2%) | 11 (2.2%) | 596 | 84.4% |

Native floor (init / repeats vs `native-cont`):

| label | g | J30_g | W30_g | final W10 | final W30 | d05 (Å) |
|---|---|---|---|---|---|---|
| native-cont | 18 | 1.7% | 0.0% | 0.0% | 0.0% | +0.0000 |
| native-trunk | 18 | 1.7% | 1.5% | 1.8% | 1.5% | -0.0216 |
| N2 | 18 | 1.7% | 1.2% | 1.5% | 1.3% | -0.0007 |
| native-trunk2 | 18 | 1.7% | 1.8% | 2.1% | 1.8% | -0.0104 |
| native-trunk3 | 18 | 1.7% | 1.7% | 2.0% | 1.7% | -0.0123 |

Spearman correlations across the 16 RIB runs (rank permutation test, 20 000 draws):

| x | y | Spearman rho | n | permutation p (20k) |
|---|---|---|---|---|
| J30_g | d05 | +0.848 | 16 | 0.0000 |
| J30_g | final_W10 | +0.944 | 16 | 0.0000 |
| W30_g | d05 | +0.727 | 16 | 0.0024 |
| W30_g | final_W10 | +0.976 | 16 | 0.0000 |
| stable_wrong | d05 | -0.186 | 15 | 0.4980 |
| stable_wrong | final_W10 | +0.166 | 15 | 0.5496 |
| J30_g | W30_g | +0.918 | 16 | 0.0000 |

GO / GOF — pose noise at the first update of each stage
(both never enter local search, so `g` is the last update and `W30_g` is the final W30):

| label | stage | first it | res (Å) | J30 | W30 | pmax | nsig |
|---|---|---|---|---|---|---|---|
| GO | 2 | 3 | 17.23 | 20.0% | 18.2% | 0.309 | 14.0 |
| GO | 3 | 15 | 10.05 | 2.0% | 4.1% | 0.755 | 8.0 |
| GO | 4 | 21 | 9.10 | 1.9% | 4.5% | 0.810 | 10.0 |
| GO | 5 | 24 | 8.61 | 2.1% | 4.6% | 0.800 | 22.0 |
| GO | 6 | 27 | 8.46 | 2.1% | 4.8% | 0.633 | 12.0 |
| GO | 7 | 29 | 8.46 | 2.3% | 4.7% | 0.297 | 20.0 |
| GOF | 2 | 3 | 17.23 | 20.0% | 18.2% | 0.309 | 14.0 |
| GOF | 3 | 4 | 13.40 | 8.1% | 14.6% | 0.581 | 9.0 |
| GOF | 4 | 6 | 9.84 | 4.7% | 12.0% | 0.763 | 11.0 |
| GOF | 5 | 9 | 9.10 | 4.0% | 10.9% | 0.754 | 11.0 |
| GOF | 6 | 11 | 8.61 | 4.2% | 10.6% | 0.550 | 23.0 |
| GOF | 7 | 13 | 8.61 | 4.1% | 10.2% | 0.248 | 12.0 |

Full per-update `J30` / `W30` / `pmax` / `nsig` for every update of `GO` and `GOF`:
`runs/D4/jumpers/rib/summary.md`, `rib/GO.csv`, `rib/GOF.csv`.

![[rib_j30_vs_update.svg]]

![[rib_w30_vs_update.svg]]

![[rib_j30_vs_resolution.svg]]

![[rib_pmax_vs_resolution.svg]]

## Caveats

- **Prefix iterations are shared.** Every `--continue` fork's it000–it003 are symlinks to its
  origin run, so those d_k values are identical across the origin and all its forks; the early
  points of every curve coincide and overdraw in the plots. The first own update of a fork
  from it003 is k = 4.
- **W is measured against one native realisation**, so it has a nonzero floor: the native
  repeats (`native-trunk`, `native-cnf2`/`N2`, `native-trunk2`, and on HA/RIB the rebuilt
  `native-trunk3`) are the floor rows, not zero.
- **`GO`/`GOF` have no local search.** They only run the global ladder, so `g` is their last
  update; their `W30_g` is the final W30 and their jump statistics are compared to the
  local-refined runs only through those two quantities. Both are far worse than the native
  rows on resolution (`d05` +0.34 BG, +0.71/+0.75 HA, +1.39/+1.61 RIB), which is the
  global-only null result of [[EXP-D4-STRATEGY-REPORTS]]; the pose metrics here do not rescue it.

**Lead reading of the GO/GOF rows (2026-11-28).** HA and RIB GO/GOF are pose-region failures like PL/PLF (W30 at the end 22-24 % HA, 5-10 % RIB vs native 1.5-1.7 %). BG GO/GOF are not (W30 0.4 %) yet lose 0.34 A at 0.5: at equal finest step the posterior is far broader than native local search (pmax 0.55 vs 0.94 BG, 0.30 vs 0.95 RIB; nsig 15-20 vs 3), i.e. without the local-search orientational prior the weight spreads over many significant leaves, which blurs the reconstruction. Both failure modes point to the same conclusion: the native global phase length and the native local-search prior are both needed; D4 has no default candidate.

- **BG counts are small.** BG's W30 sets at g are 0–29 particles of 4501 (0.0–0.6%) and its
  W10 at the end 0–1.2%; BG correlations therefore rest on those counts.
- **Runs with an empty W30 set** (all five BG native runs and BG FL/FL-2) leave
  stillJumping / stableWrong undefined; those rows are excluded from the `stable_wrong`
  correlations (n = 24 BG, 17 HA, 15 RIB).
- **`d05` is a map-resolution statistic, not a pose statistic**; the correlations above are
  rank associations across runs, not per-particle statements.
- `run_it000_data.star` is the input STAR; RIB's carries no confidence columns. It is used
  only as the k-1 reference for k = 1, which is not reported.
- HA `PLF` is the first-ladder-build run that converged prematurely at it009 ([[D4]]); it is
  included as a run of the campaign, not as the HA PLF quality column.

## Regenerating

```bash
cd /opt/relion-opt-tools/testbed
python3 runs/D4/jumpers/jumpers.py --sp bg  --check-svg
python3 runs/D4/jumpers/jumpers.py --sp ha  --check-svg
python3 runs/D4/jumpers/jumpers.py --sp rib --check-svg
```

Each call prints per-run lines and writes `<sp>/<label>.csv`, `<sp>/summary.md` and the four
SVGs; `--check-svg` parses every SVG with `xml.etree` and reports the polyline/point counts.
Label→path is parsed from `runs/D4/reports/_make_compare.sh`, the same source `compare.md`
was built from.
