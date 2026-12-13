# Per-iteration tables (bg), D4 FL campaign, builds/D4M2

FSC resolution = rlnCurrentResolution of run_itNNN_half1_model.star (final row: run_model.star); order = run_itNNN_sampling.star; wall = mtime difference of consecutive half1_model.star (first own iteration from launcher start, includes restart start-up).

### trunk

launcher WALL_SECONDS 162.7; full native trunk

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | trunk |
| 4 | 9.099 | 2 | 5.1 | trunk |
| 5 | 9.367 | 2 | 5.1 | trunk |
| 6 | 9.099 | 2 | 5.0 | trunk |
| 7 | 8.846 | 2 | 5.0 | trunk |
| 8 | 9.099 | 2 | 5.0 | trunk |
| 9 | 7.582 | 3 | 6.3 | trunk |
| 10 | 7.582 | 3 | 8.6 | trunk |
| 11 | 6.635 | 4 | 5.3 | trunk |
| 12 | 6.635 | 4 | 5.5 | trunk |
| 13 | 4.825 | 5 | 6.8 | trunk |
| 14 | 4.615 | 5 | 6.5 | trunk |
| 15 | 4.615 | 5 | 6.7 | trunk |
| 16 | 4.615 | 6 | 7.2 | trunk |
| 17 | 4.615 | 6 | 7.1 | trunk |
| 18 | 4.615 | 7 | 10.0 | trunk |
| 19 | 4.615 | 7 | 9.9 | trunk |
| 20 | 4.615 | 7 | 9.9 | trunk |
| final | 3.747 | 7 | 15.0 | trunk (final joined iteration 21) |

### N2

launcher WALL_SECONDS 132.8; sum of own iteration rows 132.3 s; iterations 0–3 from trunk; suffix from it010 = 88.2 s

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | trunk |
| 4 | 9.099 | 2 | 8.8 | own (includes restart start-up) |
| 5 | 9.367 | 2 | 5.0 | own |
| 6 | 9.099 | 2 | 4.9 | own |
| 7 | 8.846 | 2 | 4.9 | own |
| 8 | 9.099 | 2 | 5.0 | own |
| 9 | 7.582 | 3 | 7.1 | own |
| 10 | 7.582 | 3 | 8.5 | own |
| 11 | 6.635 | 4 | 5.1 | own |
| 12 | 6.635 | 4 | 5.3 | own |
| 13 | 4.825 | 5 | 6.6 | own |
| 14 | 4.615 | 5 | 6.4 | own |
| 15 | 4.615 | 5 | 6.6 | own |
| 16 | 4.615 | 6 | 7.1 | own |
| 17 | 4.615 | 6 | 7.0 | own |
| 18 | 4.615 | 7 | 9.8 | own |
| 19 | 4.615 | 7 | 9.8 | own |
| 20 | 4.615 | 7 | 9.7 | own |
| final | 3.747 | 7 | 14.8 | own (final joined iteration 21) |

### FL

launcher WALL_SECONDS 75.9 (suffix from it010, vs N2 suffix 88.2 s); sum of own iteration rows 75.6 s; iterations 0–3 from trunk, 4–10 from N2 prefix

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | trunk |
| 4 | 9.099 | 2 | 8.8 | N2 prefix |
| 5 | 9.367 | 2 | 5.0 | N2 prefix |
| 6 | 9.099 | 2 | 4.9 | N2 prefix |
| 7 | 8.846 | 2 | 4.9 | N2 prefix |
| 8 | 9.099 | 2 | 5.0 | N2 prefix |
| 9 | 7.582 | 3 | 7.1 | N2 prefix |
| 10 | 7.582 | 3 | 8.5 | N2 prefix |
| 11 | 6.635 | 4 | 9.0 | own (includes restart start-up) |
| 12 | 6.635 | 4 | 5.3 | own |
| 13 | 4.825 | 5 | 6.6 | own |
| 14 | 4.615 | 5 | 6.4 | own |
| 15 | 4.615 | 5 | 6.6 | own |
| 16 | 4.615 | 6 | 7.0 | own |
| 17 | 4.615 | 7 | 9.9 | own |
| 18 | 4.615 | 7 | 9.8 | own |
| final | 3.703 | 7 | 15.0 | own (final joined iteration 19) |

### FL-2

launcher WALL_SECONDS 74.8 (suffix from it010, vs N2 suffix 88.2 s); sum of own iteration rows 74.5 s; iterations 0–3 from trunk, 4–10 from N2 prefix

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | trunk |
| 4 | 9.099 | 2 | 8.8 | N2 prefix |
| 5 | 9.367 | 2 | 5.0 | N2 prefix |
| 6 | 9.099 | 2 | 4.9 | N2 prefix |
| 7 | 8.846 | 2 | 4.9 | N2 prefix |
| 8 | 9.099 | 2 | 5.0 | N2 prefix |
| 9 | 7.582 | 3 | 7.1 | N2 prefix |
| 10 | 7.582 | 3 | 8.5 | N2 prefix |
| 11 | 6.635 | 4 | 7.4 | own (includes restart start-up) |
| 12 | 6.635 | 4 | 5.3 | own |
| 13 | 4.825 | 5 | 6.7 | own |
| 14 | 4.615 | 5 | 6.4 | own |
| 15 | 4.615 | 5 | 6.7 | own |
| 16 | 4.615 | 6 | 7.1 | own |
| 17 | 4.615 | 7 | 9.9 | own |
| 18 | 4.615 | 7 | 9.8 | own |
| final | 3.703 | 7 | 15.1 | own (final joined iteration 19) |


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


# Per-iteration tables (rib), D4 FL campaign, builds/D4M2

FSC resolution = rlnCurrentResolution of run_itNNN_half1_model.star (final row: run_model.star); order = run_itNNN_sampling.star; wall = mtime difference of consecutive half1_model.star (first own iteration from launcher start, includes restart start-up).

### trunk

launcher WALL_SECONDS 2022.6; full native trunk

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 7.2 | trunk |
| 1 | 60.300 | 2 | 102.8 | trunk |
| 2 | 21.927 | 2 | 121.4 | trunk |
| 3 | 17.229 | 2 | 49.9 | trunk |
| 4 | 15.561 | 2 | 55.3 | trunk |
| 5 | 14.618 | 2 | 54.9 | trunk |
| 6 | 14.188 | 2 | 52.2 | trunk |
| 7 | 13.400 | 2 | 53.9 | trunk |
| 8 | 14.188 | 2 | 50.8 | trunk |
| 9 | 13.038 | 2 | 54.1 | trunk |
| 10 | 13.400 | 2 | 54.6 | trunk |
| 11 | 13.038 | 2 | 53.9 | trunk |
| 12 | 12.695 | 2 | 54.2 | trunk |
| 13 | 12.369 | 2 | 54.4 | trunk |
| 14 | 13.400 | 2 | 54.6 | trunk |
| 15 | 9.459 | 3 | 71.8 | trunk |
| 16 | 9.459 | 3 | 84.9 | trunk |
| 17 | 9.277 | 3 | 78.3 | trunk |
| 18 | 9.277 | 3 | 78.4 | trunk |
| 19 | 8.463 | 4 | 55.3 | trunk |
| 20 | 8.317 | 4 | 56.9 | trunk |
| 21 | 8.317 | 4 | 57.1 | trunk |
| 22 | 7.781 | 5 | 57.3 | trunk |
| 23 | 7.781 | 5 | 60.2 | trunk |
| 24 | 7.657 | 6 | 66.7 | trunk |
| 25 | 7.657 | 6 | 65.2 | trunk |
| 26 | 7.537 | 7 | 89.4 | trunk |
| 27 | 7.537 | 7 | 90.4 | trunk |
| 28 | 7.537 | 7 | 91.2 | trunk |
| final | 4.467 | 7 | 144.6 | trunk (final joined iteration 29) |

### N2

launcher WALL_SECONDS 1450.5; sum of own iteration rows 1449.9 s; iterations 0–3 from trunk; suffix from it018 = 691.5 s

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 7.2 | trunk |
| 1 | 60.300 | 2 | 102.8 | trunk |
| 2 | 21.927 | 2 | 121.4 | trunk |
| 3 | 17.229 | 2 | 49.9 | trunk |
| 4 | 15.561 | 2 | 60.0 | own (includes restart start-up) |
| 5 | 14.618 | 2 | 43.6 | own |
| 6 | 14.188 | 2 | 43.6 | own |
| 7 | 13.400 | 2 | 44.6 | own |
| 8 | 13.038 | 2 | 44.6 | own |
| 9 | 13.038 | 2 | 44.0 | own |
| 10 | 13.400 | 2 | 43.0 | own |
| 11 | 13.038 | 2 | 42.0 | own |
| 12 | 12.695 | 2 | 41.4 | own |
| 13 | 12.695 | 2 | 40.6 | own |
| 14 | 13.400 | 2 | 39.4 | own |
| 15 | 9.459 | 3 | 65.4 | own |
| 16 | 9.459 | 3 | 70.9 | own |
| 17 | 9.277 | 3 | 67.9 | own |
| 18 | 9.277 | 3 | 67.4 | own |
| 19 | 8.463 | 4 | 41.5 | own |
| 20 | 8.317 | 4 | 42.8 | own |
| 21 | 8.317 | 4 | 42.4 | own |
| 22 | 7.781 | 5 | 43.4 | own |
| 23 | 7.781 | 5 | 47.5 | own |
| 24 | 7.657 | 6 | 52.9 | own |
| 25 | 7.657 | 6 | 52.5 | own |
| 26 | 7.537 | 7 | 79.4 | own |
| 27 | 7.537 | 7 | 78.9 | own |
| 28 | 7.537 | 7 | 78.4 | own |
| final | 4.467 | 7 | 131.8 | own (final joined iteration 29) |

### FL

launcher WALL_SECONDS 690.0 (suffix from it018, vs N2 suffix 691.5 s); sum of own iteration rows 689.5 s; iterations 0–3 from trunk, 4–18 from N2 prefix

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 7.2 | trunk |
| 1 | 60.300 | 2 | 102.8 | trunk |
| 2 | 21.927 | 2 | 121.4 | trunk |
| 3 | 17.229 | 2 | 49.9 | trunk |
| 4 | 15.561 | 2 | 60.0 | N2 prefix |
| 5 | 14.618 | 2 | 43.6 | N2 prefix |
| 6 | 14.188 | 2 | 43.6 | N2 prefix |
| 7 | 13.400 | 2 | 44.6 | N2 prefix |
| 8 | 13.038 | 2 | 44.6 | N2 prefix |
| 9 | 13.038 | 2 | 44.0 | N2 prefix |
| 10 | 13.400 | 2 | 43.0 | N2 prefix |
| 11 | 13.038 | 2 | 42.0 | N2 prefix |
| 12 | 12.695 | 2 | 41.4 | N2 prefix |
| 13 | 12.695 | 2 | 40.6 | N2 prefix |
| 14 | 13.400 | 2 | 39.4 | N2 prefix |
| 15 | 9.459 | 3 | 65.4 | N2 prefix |
| 16 | 9.459 | 3 | 70.9 | N2 prefix |
| 17 | 9.277 | 3 | 67.9 | N2 prefix |
| 18 | 9.277 | 3 | 67.4 | N2 prefix |
| 19 | 8.463 | 4 | 56.6 | own (includes restart start-up) |
| 20 | 8.317 | 4 | 39.3 | own |
| 21 | 8.317 | 4 | 40.0 | own |
| 22 | 7.781 | 5 | 40.8 | own |
| 23 | 7.781 | 5 | 45.6 | own |
| 24 | 7.657 | 6 | 50.5 | own |
| 25 | 7.657 | 6 | 50.4 | own |
| 26 | 7.537 | 7 | 78.8 | own |
| 27 | 7.537 | 7 | 78.8 | own |
| 28 | 7.537 | 7 | 77.6 | own |
| final | 4.467 | 7 | 131.3 | own (final joined iteration 29) |

