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

