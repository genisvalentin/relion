# D4 jumpers — RIB (ribosome 30k, FIX-RIB-30K; C1, N = 30000)

Offline analysis of the saved per-iteration STARs; no refinement, no GPU. Script: `runs/D4/jumpers/jumpers.py`.

* **d_k** — symmetry-aware angular distance (geodesic angle of `E1^T (L E2 R)`, min over the C1 operators) between a particle's pose in iteration k-1 and k; particles matched by `rlnImageName`.
* **J30 / J10** — fraction of particles with d_k > 30° / > 10°; **d_med** — median d_k.
* **W30 / W10** — fraction of particles > 30° / > 10° from the same particle's pose in the native reference FINAL iteration (`native-cont`, `pass3c/rib/cont`, it028).
* **g** — last global update (last iteration with `local = no` before local search starts; runs that never go local use their final iteration).
* **stillJumping / stableWrong** — of the particles > 30° wrong at g (W30 set): fraction still jumping at g (d_g > 30°) / fraction stable-but-wrong (d_g ≤ 10°).
* **endW10←gW30** — of the particles > 10° from native at the END of the run, fraction that were already > 30° wrong at g.
* **d05** — the run's final Δ0.5 Å from `reports/rib/compare.md`; W10/W30 final are at the run's last iteration.

Prefix iterations of a `--continue` fork are symlinks to the origin run, so their d_k values are shared with that origin (and with every other fork of it).

## Per-run summary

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

## W30 set at g — counts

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

## Global-only runs — per-update table (GO, GOF)

`GO` and `GOF` never enter local search, so `g` is their final update and `W30_g` there is the final W30. `stage` is the ladder stage of that update from the run's `refine_report.py table` JSON (blank for the it001/it002 prefix updates). `it` is the update index k of the reported step (k-1 → k).

| label | it | stage | res (Å) | J30 | W30 | pmax | nsig |
|---|---|---|---|---|---|---|---|
| GO | 2 | — | 21.93 | 24.0% | 31.6% | 0.056 | 94.0 |
| GO | 3 | 2 | 17.23 | 20.0% | 18.2% | 0.309 | 14.0 |
| GO | 4 | 2 | 15.56 | 8.3% | 14.6% | 0.534 | 9.0 |
| GO | 5 | 2 | 14.62 | 6.2% | 12.5% | 0.660 | 8.0 |
| GO | 6 | 2 | 14.19 | 5.5% | 10.9% | 0.723 | 8.0 |
| GO | 7 | 2 | 13.40 | 4.8% | 9.4% | 0.753 | 8.0 |
| GO | 8 | 2 | 14.19 | 4.3% | 8.3% | 0.785 | 8.0 |
| GO | 9 | 2 | 13.04 | 3.8% | 7.4% | 0.806 | 8.0 |
| GO | 10 | 2 | 13.40 | 3.5% | 6.6% | 0.820 | 8.0 |
| GO | 11 | 2 | 13.04 | 3.1% | 6.0% | 0.827 | 8.0 |
| GO | 12 | 2 | 12.69 | 3.1% | 5.4% | 0.822 | 8.0 |
| GO | 13 | 2 | 12.69 | 3.0% | 4.8% | 0.838 | 8.0 |
| GO | 14 | 2 | 13.40 | 3.0% | 4.2% | 0.828 | 8.0 |
| GO | 15 | 3 | 10.05 | 2.0% | 4.1% | 0.755 | 8.0 |
| GO | 16 | 3 | 9.84 | 2.1% | 4.2% | 0.947 | 8.0 |
| GO | 17 | 3 | 10.05 | 2.2% | 4.4% | 0.961 | 8.0 |
| GO | 18 | 3 | 9.84 | 2.3% | 4.3% | 0.961 | 7.0 |
| GO | 19 | 3 | 9.65 | 2.2% | 4.3% | 0.956 | 8.0 |
| GO | 20 | 3 | 10.05 | 2.1% | 4.5% | 0.962 | 8.0 |
| GO | 21 | 4 | 9.10 | 1.9% | 4.5% | 0.810 | 10.0 |
| GO | 22 | 4 | 9.10 | 2.0% | 4.6% | 0.945 | 10.0 |
| GO | 23 | 4 | 9.10 | 2.0% | 4.6% | 0.945 | 10.0 |
| GO | 24 | 5 | 8.61 | 2.1% | 4.6% | 0.800 | 22.0 |
| GO | 25 | 5 | 8.61 | 2.2% | 4.7% | 0.879 | 22.0 |
| GO | 26 | 5 | 8.61 | 2.3% | 4.8% | 0.873 | 22.0 |
| GO | 27 | 6 | 8.46 | 2.1% | 4.8% | 0.633 | 12.0 |
| GO | 28 | 6 | 8.46 | 2.1% | 4.9% | 0.686 | 11.0 |
| GO | 29 | 7 | 8.46 | 2.3% | 4.7% | 0.297 | 20.0 |
| GO | 30 | 7 | 8.46 | 2.0% | 4.8% | 0.321 | 20.0 |
| GO | 31 | 7 | 8.46 | 2.1% | 5.0% | 0.304 | 20.0 |
| GO | 32 | 7 | 8.46 | 2.2% | 5.0% | 0.312 | 20.0 |
| GOF | 2 | — | 21.93 | 24.0% | 31.6% | 0.056 | 94.0 |
| GOF | 3 | 2 | 17.23 | 20.0% | 18.2% | 0.309 | 14.0 |
| GOF | 4 | 3 | 13.40 | 8.1% | 14.6% | 0.581 | 9.0 |
| GOF | 5 | 3 | 11.49 | 6.3% | 12.7% | 0.885 | 8.0 |
| GOF | 6 | 4 | 9.84 | 4.7% | 12.0% | 0.763 | 11.0 |
| GOF | 7 | 4 | 9.46 | 4.7% | 11.3% | 0.935 | 11.0 |
| GOF | 8 | 4 | 9.46 | 4.5% | 10.9% | 0.964 | 11.0 |
| GOF | 9 | 5 | 9.10 | 4.0% | 10.9% | 0.754 | 11.0 |
| GOF | 10 | 5 | 9.10 | 4.0% | 10.9% | 0.860 | 11.0 |
| GOF | 11 | 6 | 8.61 | 4.2% | 10.6% | 0.550 | 23.0 |
| GOF | 12 | 6 | 8.93 | 4.3% | 10.3% | 0.591 | 23.0 |
| GOF | 13 | 7 | 8.61 | 4.1% | 10.2% | 0.248 | 12.0 |
| GOF | 14 | 7 | 8.61 | 4.1% | 10.1% | 0.279 | 12.0 |
| GOF | 15 | 7 | 8.61 | 4.0% | 10.1% | 0.295 | 12.0 |

W30 and pmax at the first update of each stage:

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

## Native floor (init / repeats vs `native-cont`)

| label | g | J30_g | W30_g | final W10 | final W30 | d05 (Å) |
|---|---|---|---|---|---|---|
| native-cont | 18 | 1.7% | 0.0% | 0.0% | 0.0% | +0.0000 |
| native-trunk | 18 | 1.7% | 1.5% | 1.8% | 1.5% | -0.0216 |
| N2 | 18 | 1.7% | 1.2% | 1.5% | 1.3% | -0.0007 |
| native-trunk2 | 18 | 1.7% | 1.8% | 2.1% | 1.8% | -0.0104 |
| native-trunk3 | 18 | 1.7% | 1.7% | 2.0% | 1.7% | -0.0123 |

## Spearman correlations across runs (RIB, n = number of runs with both values)

| x | y | Spearman rho | n | permutation p (20k) |
|---|---|---|---|---|
| J30_g | d05 | +0.848 | 16 | 0.0000 |
| J30_g | final_W10 | +0.944 | 16 | 0.0000 |
| W30_g | d05 | +0.727 | 16 | 0.0024 |
| W30_g | final_W10 | +0.976 | 16 | 0.0000 |
| stable_wrong | d05 | -0.186 | 15 | 0.4980 |
| stable_wrong | final_W10 | +0.166 | 15 | 0.5496 |
| J30_g | W30_g | +0.918 | 16 | 0.0000 |

Sign of `d05`: positive = worse 0.5 crossing than `native-cont`.

## Plots

`j30_vs_update.svg`, `w30_vs_update.svg` (per update, all runs), `j30_vs_resolution.svg` (global updates only, better resolution to the right), `pmax_vs_resolution.svg` (all updates). One polyline per run; all runs share the symlinked prefix iterations, so their early points coincide and overdraw.

## Regenerate

```bash
cd /opt/relion-opt-tools/testbed
python3 runs/D4/jumpers/jumpers.py --sp rib --check-svg
```

