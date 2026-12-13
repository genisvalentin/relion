# Per-iteration tables — bg2

```
Per-iteration table for D4 trunk/fork runs: iteration, FSC resolution, healpix order, wall.
- FSC resolution: RELION's gold-standard auto-refine resolution after that iteration ('Auto-refine: Resolution=',
  harness inventory field log_resolution_A); for the last refinement iteration (not followed by another
  'Auto-refine' block) the model's rlnCurrentResolution (model_resolution_A) is shown instead, marked *.
- Healpix order: sampling of that iteration (run_itNNN_sampling.star via inventory).
- Wall: mtime difference of consecutive run_itNNN_optimiser.star (end of iteration N minus end of N-1);
  final joined iteration: run_optimiser.star minus the last run_itNNN_optimiser.star.
  First continued iteration of a fork includes process start-up and restart reading (marked +).
  Fork iterations <= 3 are the trunk's (shared prefix).
Usage: iter_table.py CAMPAIGN_DIR TRUNK_NAME RUN_NAME...```

## trunk

| iteration | FSC resolution (Å) | healpix order | wall (s) | from |
|---|---|---|---|---|
| 1 | 53.08 | 2 | 7.0 | this run |
| 2 | 12.74 | 2 | 16.3 | this run |
| 3 | 9.95 | 2 | 4.4 | this run |
| 4 | 9.10 | 2 | 5.0 | this run |
| 5 | 9.37 | 2 | 5.1 | this run |
| 6 | 9.10 | 2 | 5.0 | this run |
| 7 | 8.85 | 2 | 5.0 | this run |
| 8 | 9.10 | 2 | 5.0 | this run |
| 9 | 7.58 | 3 | 6.3 | this run |
| 10 | 7.58 | 3 | 8.6 | this run |
| 11 | 6.63 | 4 | 5.3 | this run |
| 12 | 6.63 | 4 | 5.5 | this run |
| 13 | 4.83 | 5 | 6.8 | this run |
| 14 | 4.62 | 5 | 6.5 | this run |
| 15 | 4.62 | 5 | 6.7 | this run |
| 16 | 4.62 | 6 | 7.2 | this run |
| 17 | 4.62 | 6 | 7.1 | this run |
| 18 | 4.62 | 7 | 10.0 | this run |
| 19 | 4.62 | 7 | 9.9 | this run |
| 20 | 4.62 | 7 | 9.9 | this run |
| final (joined) | — | — | 15.0 | this run |
| **sum** | | | **157.7** | |

## cnf-1

| iteration | FSC resolution (Å) | healpix order | wall (s) | from |
|---|---|---|---|---|
| 1 | 53.08 | 2 | 7.0 | trunk |
| 2 | 12.74 | 2 | 16.3 | trunk |
| 3 | 9.95 | 2 | 4.4 | trunk |
| 4 | 9.10 | 2 | 5.0 + | this run |
| 5 | 9.37 | 2 | 4.9 | this run |
| 6 | 9.10 | 2 | 4.8 | this run |
| 7 | 8.85 | 2 | 4.8 | this run |
| 8 | 9.10 | 2 | 4.9 | this run |
| 9 | 7.58 | 3 | 6.2 | this run |
| 10 | 7.58 | 3 | 8.4 | this run |
| 11 | 6.63 | 4 | 5.1 | this run |
| 12 | 6.63 | 4 | 5.3 | this run |
| 13 | 4.83 | 5 | 6.6 | this run |
| 14 | 4.62 | 5 | 6.4 | this run |
| 15 | 4.62 | 5 | 6.6 | this run |
| 16 | 4.62 | 6 | 7.1 | this run |
| 17 | 4.62 | 6 | 7.0 | this run |
| 18 | 4.62 | 7 | 9.9 | this run |
| 19 | 4.62 | 7 | 9.8 | this run |
| 20 | 4.62 | 7 | 9.8 | this run |
| final (joined) | — | — | 14.8 | this run |
| **sum** | | | **154.8** | |

## p3g-1

| iteration | FSC resolution (Å) | healpix order | wall (s) | from |
|---|---|---|---|---|
| 1 | 53.08 | 2 | 7.0 | trunk |
| 2 | 12.74 | 2 | 16.3 | trunk |
| 3 | 9.95 | 2 | 4.4 | trunk |
| 4 | 8.38 | 2 | 5.8 + | this run |
| 5 | 8.17 | 2 | 5.9 | this run |
| 6 | 8.17 | 2 | 5.9 | this run |
| 7 | 7.08 | 3 | 6.6 | this run |
| 8 | 7.08 | 3 | 7.4 | this run |
| 9 | 6.63 | 4 | 5.2 | this run |
| 10 | 6.63 | 4 | 5.4 | this run |
| 11 | 4.83 | 5 | 6.8 | this run |
| 12 | 4.83 | 5 | 6.6 | this run |
| 13 | 4.62 | 6 | 7.0 | this run |
| 14 | 4.62 | 6 | 7.3 | this run |
| 15 | 4.62 | 7 | 10.2 | this run |
| 16 | 4.62 | 7 | 10.0 | this run |
| 17 | 4.62 | 7 | 10.0 | this run |
| final (joined) | — | — | 15.3 | this run |
| **sum** | | | **142.9** | |

## p3f-1

| iteration | FSC resolution (Å) | healpix order | wall (s) | from |
|---|---|---|---|---|
| 1 | 53.08 | 2 | 7.0 | trunk |
| 2 | 12.74 | 2 | 16.3 | trunk |
| 3 | 9.95 | 2 | 4.4 | trunk |
| 4 | 8.38 | 2 | 5.7 + | this run |
| 5 | 8.17 | 2 | 5.8 | this run |
| 6 | 8.17 | 2 | 5.7 | this run |
| 7 | 7.08 | 3 | 6.5 | this run |
| 8 | 7.08 | 3 | 7.2 | this run |
| 9 | 4.83 | 4 | 5.9 | this run |
| 10 | 4.83 | 4 | 7.1 | this run |
| 11 | 4.62 | 5 | 8.6 | this run |
| 12 | 4.62 | 5 | 7.7 | this run |
| 13 | 4.62 | 6 | 9.7 | this run |
| 14 | 4.62 | 6 | 9.7 | this run |
| 15 | 4.62 | 7 | 26.9 | this run |
| 16 | 4.62 | 7 | 30.3 | this run |
| 17 | 4.62 | 7 | 29.5 | this run |
| final (joined) | — | — | 15.2 | this run |
| **sum** | | | **209.2** | |

