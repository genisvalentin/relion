# Per-iteration tables (ha), D4 FL campaign, builds/D4M2

FSC resolution = rlnCurrentResolution of run_itNNN_half1_model.star (final row: run_model.star); order = run_itNNN_sampling.star; wall = mtime difference of consecutive half1_model.star (first own iteration from launcher start, includes restart start-up).

### trunk

launcher WALL_SECONDS 1417.1; full native trunk

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 30.487 | 2 | 99.4 | trunk |
| 2 | 16.768 | 2 | 43.5 | trunk |
| 3 | 9.864 | 2 | 53.6 | trunk |
| 4 | 9.064 | 2 | 49.6 | trunk |
| 5 | 8.825 | 2 | 50.3 | trunk |
| 6 | 8.825 | 2 | 47.5 | trunk |
| 7 | 8.384 | 3 | 82.3 | trunk |
| 8 | 8.180 | 3 | 108.0 | trunk |
| 9 | 8.180 | 3 | 103.5 | trunk |
| 10 | 8.180 | 3 | 106.4 | trunk |
| 11 | 8.180 | 3 | 106.4 | trunk |
| 12 | 7.799 | 4 | 51.8 | trunk |
| 13 | 7.985 | 4 | 53.7 | trunk |
| 14 | 7.799 | 5 | 88.9 | trunk |
| 15 | 7.985 | 5 | 86.6 | trunk |
| 16 | 7.985 | 5 | 84.9 | trunk |
| final | 6.097 | 5 | 195.4 | trunk (final joined iteration 17) |

### N2

launcher WALL_SECONDS 1243.5; sum of own iteration rows 1243.1 s; iterations 0–3 from trunk; suffix from it011 = 576.1 s

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 30.487 | 2 | 99.4 | trunk |
| 2 | 16.768 | 2 | 43.5 | trunk |
| 3 | 9.864 | 2 | 53.6 | trunk |
| 4 | 9.064 | 2 | 64.2 | own (includes restart start-up) |
| 5 | 8.825 | 2 | 47.1 | own |
| 6 | 8.825 | 2 | 46.9 | own |
| 7 | 8.384 | 3 | 83.8 | own |
| 8 | 8.180 | 3 | 108.0 | own |
| 9 | 8.180 | 3 | 106.2 | own |
| 10 | 8.180 | 3 | 105.6 | own |
| 11 | 8.180 | 3 | 105.1 | own |
| 12 | 7.799 | 4 | 52.5 | own |
| 13 | 7.985 | 4 | 57.5 | own |
| 14 | 7.799 | 5 | 90.1 | own |
| 15 | 7.985 | 5 | 90.2 | own |
| 16 | 7.985 | 5 | 87.1 | own |
| final | 6.210 | 5 | 198.8 | own (final joined iteration 17) |

### FL

launcher WALL_SECONDS 560.9 (suffix from it011, vs N2 suffix 576.1 s); sum of own iteration rows 560.5 s; iterations 0–3 from trunk, 4–11 from N2 prefix

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 30.487 | 2 | 99.4 | trunk |
| 2 | 16.768 | 2 | 43.5 | trunk |
| 3 | 9.864 | 2 | 53.6 | trunk |
| 4 | 9.064 | 2 | 64.2 | N2 prefix |
| 5 | 8.825 | 2 | 47.1 | N2 prefix |
| 6 | 8.825 | 2 | 46.9 | N2 prefix |
| 7 | 8.384 | 3 | 83.8 | N2 prefix |
| 8 | 8.180 | 3 | 108.0 | N2 prefix |
| 9 | 8.180 | 3 | 106.2 | N2 prefix |
| 10 | 8.180 | 3 | 105.6 | N2 prefix |
| 11 | 8.180 | 3 | 105.1 | N2 prefix |
| 12 | 7.799 | 4 | 57.0 | own (includes restart start-up) |
| 13 | 7.985 | 4 | 52.9 | own |
| 14 | 7.799 | 5 | 88.4 | own |
| 15 | 7.985 | 5 | 85.2 | own |
| 16 | 7.985 | 5 | 81.5 | own |
| final | 6.210 | 5 | 195.6 | own (final joined iteration 17) |

