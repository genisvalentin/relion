# D4 jumpers — HA (haemagglutinin 50k, FIX-HA-50K; C3, N = 50000)

Offline analysis of the saved per-iteration STARs; no refinement, no GPU. Script: `runs/D4/jumpers/jumpers.py`.

* **d_k** — symmetry-aware angular distance (geodesic angle of `E1^T (L E2 R)`, min over the C3 operators) between a particle's pose in iteration k-1 and k; particles matched by `rlnImageName`.
* **J30 / J10** — fraction of particles with d_k > 30° / > 10°; **d_med** — median d_k.
* **W30 / W10** — fraction of particles > 30° / > 10° from the same particle's pose in the native reference FINAL iteration (`native-cont`, `pass3c/ha/cont`, it016).
* **g** — last global update (last iteration with `local = no` before local search starts; runs that never go local use their final iteration).
* **stillJumping / stableWrong** — of the particles > 30° wrong at g (W30 set): fraction still jumping at g (d_g > 30°) / fraction stable-but-wrong (d_g ≤ 10°).
* **endW10←gW30** — of the particles > 10° from native at the END of the run, fraction that were already > 30° wrong at g.
* **d05** — the run's final Δ0.5 Å from `reports/ha/compare.md`; W10/W30 final are at the run's last iteration.

Prefix iterations of a `--continue` fork are symlinks to the origin run, so their d_k values are shared with that origin (and with every other fork of it).

## Per-run summary

| label | g | res_g (Å) | J30_g | J10_g | W30_g | stillJumping_g | stableWrong_g | pmax_g | nsig_g | final W10 | final W30 | d05 (Å) | endW10←gW30 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| native-cont | 11 | 8.18 | 6.5% | 11.6% | 0.0% | 0.0% | 0.0% | 0.759 | 3.0 | 0.0% | 0.0% | +0.0000 | — |
| native-trunk | 11 | 8.18 | 6.6% | 11.6% | 1.1% | 48.1% | 45.0% | 0.759 | 3.0 | 1.8% | 1.1% | -0.0097 | 60.9% |
| N2 | 11 | 8.18 | 6.5% | 11.6% | 0.8% | 48.2% | 44.3% | 0.758 | 3.0 | 1.3% | 0.8% | +0.0121 | 60.6% |
| p3g | 11 | 7.98 | 6.7% | 12.0% | 9.2% | 33.1% | 59.7% | 0.539 | 3.0 | 13.8% | 9.2% | +0.1079 | 66.6% |
| p3f | 11 | 7.98 | 6.7% | 11.9% | 9.2% | 32.8% | 60.1% | 0.539 | 3.0 | 13.8% | 9.2% | +0.1316 | 66.6% |
| F | 6 | 8.18 | 8.6% | 15.1% | 14.8% | 23.3% | 68.7% | 0.681 | 4.0 | 22.0% | 14.9% | +0.1784 | 67.5% |
| M2 | 6 | 8.18 | 8.6% | 15.0% | 14.8% | 23.3% | 68.8% | 0.681 | 4.0 | 21.5% | 14.5% | +0.1509 | 65.0% |
| MG2 | 6 | 8.18 | 8.6% | 15.1% | 14.8% | 23.3% | 68.8% | 0.681 | 4.0 | 21.5% | 14.5% | +0.1516 | 65.0% |
| FL | 11 | 8.18 | 6.5% | 11.6% | 0.8% | 48.2% | 44.3% | 0.758 | 3.0 | 1.3% | 0.8% | +0.0131 | 60.7% |
| PL | 13 | 8.38 | 14.6% | 27.0% | 24.7% | 42.0% | 46.0% | 0.434 | 7.0 | 33.7% | 24.7% | +0.6020 | 73.3% |
| PLF | 9 | 8.38 | 18.3% | 31.4% | 24.0% | 52.0% | 36.8% | 0.442 | 7.0 | 36.9% | 24.0% | +1.0748 | 65.0% |
| PLF-b | 8 | 8.18 | 15.0% | 26.0% | 20.9% | 41.7% | 46.4% | 0.405 | 7.0 | 30.9% | 20.9% | +0.3752 | 67.5% |
| FP3 | 6 | 7.98 | 8.5% | 14.6% | 14.9% | 23.3% | 68.3% | 0.425 | 4.0 | 22.3% | 14.9% | +0.1029 | 66.9% |
| native-trunk2 | 11 | 8.18 | 6.6% | 11.6% | 1.1% | 47.0% | 45.4% | 0.758 | 3.0 | 1.9% | 1.2% | -0.0201 | 60.1% |
| GO | 14 | 8.38 | 13.6% | 25.4% | 22.2% | 30.6% | 55.6% | 0.427 | 7.0 | 34.7% | 22.2% | +0.7106 | 64.0% |
| GOF | 9 | 8.38 | 18.3% | 31.4% | 24.0% | 52.1% | 36.8% | 0.443 | 7.0 | 36.9% | 24.0% | +0.7482 | 65.0% |
| native-trunk3 | 11 | 8.18 | 6.5% | 11.6% | 1.5% | 46.0% | 45.7% | 0.760 | 3.0 | 2.4% | 1.5% | -0.0296 | 61.6% |

## W30 set at g — counts

| label | g | n | n W30_g | stillJumping | stableWrong | other (10–30°) | n end>10° | endW10←gW30 |
|---|---|---|---|---|---|---|---|---|
| native-cont | 11 | 50000 | 1 | 0 (0.0%) | 0 (0.0%) | 1 (100.0%) | 0 | — |
| native-trunk | 11 | 50000 | 536 | 258 (48.1%) | 241 (45.0%) | 37 (6.9%) | 878 | 60.9% |
| N2 | 11 | 50000 | 384 | 185 (48.2%) | 170 (44.3%) | 29 (7.6%) | 632 | 60.6% |
| p3g | 11 | 50000 | 4589 | 1517 (33.1%) | 2740 (59.7%) | 332 (7.2%) | 6888 | 66.6% |
| p3f | 11 | 50000 | 4596 | 1506 (32.8%) | 2761 (60.1%) | 329 (7.2%) | 6902 | 66.6% |
| F | 6 | 50000 | 7411 | 1725 (23.3%) | 5095 (68.7%) | 591 (8.0%) | 10979 | 67.5% |
| M2 | 6 | 50000 | 7413 | 1727 (23.3%) | 5097 (68.8%) | 589 (7.9%) | 10761 | 65.0% |
| MG2 | 6 | 50000 | 7412 | 1725 (23.3%) | 5096 (68.8%) | 591 (8.0%) | 10759 | 65.0% |
| FL | 11 | 50000 | 384 | 185 (48.2%) | 170 (44.3%) | 29 (7.6%) | 631 | 60.7% |
| PL | 13 | 50000 | 12372 | 5200 (42.0%) | 5691 (46.0%) | 1481 (12.0%) | 16854 | 73.3% |
| PLF | 9 | 50000 | 11993 | 6235 (52.0%) | 4412 (36.8%) | 1346 (11.2%) | 18438 | 65.0% |
| PLF-b | 8 | 50000 | 10432 | 4348 (41.7%) | 4839 (46.4%) | 1245 (11.9%) | 15456 | 67.5% |
| FP3 | 6 | 50000 | 7456 | 1740 (23.3%) | 5091 (68.3%) | 625 (8.4%) | 11147 | 66.9% |
| native-trunk2 | 11 | 50000 | 575 | 270 (47.0%) | 261 (45.4%) | 44 (7.7%) | 955 | 60.1% |
| GO | 14 | 50000 | 11120 | 3404 (30.6%) | 6186 (55.6%) | 1530 (13.8%) | 17370 | 64.0% |
| GOF | 9 | 50000 | 12005 | 6260 (52.1%) | 4416 (36.8%) | 1329 (11.1%) | 18465 | 65.0% |
| native-trunk3 | 11 | 50000 | 726 | 334 (46.0%) | 332 (45.7%) | 60 (8.3%) | 1175 | 61.6% |

## Global-only runs — per-update table (GO, GOF)

`GO` and `GOF` never enter local search, so `g` is their final update and `W30_g` there is the final W30. `stage` is the ladder stage of that update from the run's `refine_report.py table` JSON (blank for the it001/it002 prefix updates). `it` is the update index k of the reported step (k-1 → k).

| label | it | stage | res (Å) | J30 | W30 | pmax | nsig |
|---|---|---|---|---|---|---|---|
| GO | 2 | — | 16.77 | 49.3% | 57.7% | 0.545 | 3.0 |
| GO | 3 | 2 | 9.86 | 41.0% | 36.2% | 0.221 | 15.0 |
| GO | 4 | 2 | 9.06 | 18.8% | 26.7% | 0.442 | 6.0 |
| GO | 5 | 2 | 8.83 | 12.9% | 22.9% | 0.580 | 6.0 |
| GO | 6 | 2 | 8.83 | 15.9% | 24.4% | 0.655 | 5.0 |
| GO | 7 | 3 | 8.60 | 16.0% | 20.7% | 0.512 | 6.0 |
| GO | 8 | 3 | 8.38 | 14.2% | 20.0% | 0.634 | 6.0 |
| GO | 9 | 3 | 8.60 | 17.8% | 23.2% | 0.663 | 6.0 |
| GO | 10 | 4 | 8.18 | 13.6% | 20.2% | 0.340 | 7.0 |
| GO | 11 | 4 | 8.38 | 14.0% | 23.6% | 0.408 | 6.0 |
| GO | 12 | 4 | 8.18 | 13.4% | 21.0% | 0.412 | 7.0 |
| GO | 13 | 4 | 8.38 | 14.6% | 24.8% | 0.434 | 7.0 |
| GO | 14 | 4 | 8.38 | 13.6% | 22.2% | 0.427 | 7.0 |
| GOF | 2 | — | 16.77 | 49.3% | 57.7% | 0.545 | 3.0 |
| GOF | 3 | 2 | 9.86 | 41.0% | 36.2% | 0.221 | 15.0 |
| GOF | 4 | 3 | 8.83 | 19.0% | 26.4% | 0.278 | 6.0 |
| GOF | 5 | 3 | 8.60 | 12.6% | 22.9% | 0.502 | 5.0 |
| GOF | 6 | 3 | 8.60 | 16.2% | 24.7% | 0.630 | 5.0 |
| GOF | 7 | 4 | 8.18 | 16.4% | 21.8% | 0.314 | 7.0 |
| GOF | 8 | 4 | 8.18 | 15.0% | 20.8% | 0.405 | 7.0 |
| GOF | 9 | 4 | 8.38 | 18.3% | 24.0% | 0.443 | 7.0 |

W30 and pmax at the first update of each stage:

| label | stage | first it | res (Å) | J30 | W30 | pmax | nsig |
|---|---|---|---|---|---|---|---|
| GO | 2 | 3 | 9.86 | 41.0% | 36.2% | 0.221 | 15.0 |
| GO | 3 | 7 | 8.60 | 16.0% | 20.7% | 0.512 | 6.0 |
| GO | 4 | 10 | 8.18 | 13.6% | 20.2% | 0.340 | 7.0 |
| GOF | 2 | 3 | 9.86 | 41.0% | 36.2% | 0.221 | 15.0 |
| GOF | 3 | 4 | 8.83 | 19.0% | 26.4% | 0.278 | 6.0 |
| GOF | 4 | 7 | 8.18 | 16.4% | 21.8% | 0.314 | 7.0 |

## Native floor (init / repeats vs `native-cont`)

| label | g | J30_g | W30_g | final W10 | final W30 | d05 (Å) |
|---|---|---|---|---|---|---|
| native-cont | 11 | 6.5% | 0.0% | 0.0% | 0.0% | +0.0000 |
| native-trunk | 11 | 6.6% | 1.1% | 1.8% | 1.1% | -0.0097 |
| N2 | 11 | 6.5% | 0.8% | 1.3% | 0.8% | +0.0121 |
| native-trunk2 | 11 | 6.6% | 1.1% | 1.9% | 1.2% | -0.0201 |
| native-trunk3 | 11 | 6.5% | 1.5% | 2.4% | 1.5% | -0.0296 |

## Spearman correlations across runs (HA, n = number of runs with both values)

| x | y | Spearman rho | n | permutation p (20k) |
|---|---|---|---|---|
| J30_g | d05 | +0.926 | 17 | 0.0000 |
| J30_g | final_W10 | +0.928 | 17 | 0.0000 |
| W30_g | d05 | +0.860 | 17 | 0.0001 |
| W30_g | final_W10 | +0.977 | 17 | 0.0000 |
| stable_wrong | d05 | +0.141 | 17 | 0.5794 |
| stable_wrong | final_W10 | +0.224 | 17 | 0.3765 |
| J30_g | W30_g | +0.915 | 17 | 0.0000 |

Sign of `d05`: positive = worse 0.5 crossing than `native-cont`.

## Plots

`j30_vs_update.svg`, `w30_vs_update.svg` (per update, all runs), `j30_vs_resolution.svg` (global updates only, better resolution to the right), `pmax_vs_resolution.svg` (all updates). One polyline per run; all runs share the symlinked prefix iterations, so their early points coincide and overdraw.

## Regenerate

```bash
cd /opt/relion-opt-tools/testbed
python3 runs/D4/jumpers/jumpers.py --sp ha --check-svg
```

