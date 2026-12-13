### ./tn: 1200 particles, 96768 coarse entries each; reference posterior pmax median 0.380, 0.999-set size median 48

| pmax bin | particles | score err in sig. set: rms median / max (nats) | err within 30 nats: max | best pose changed | TV median / p99 / max | sig. flips mean / max | flipped mass median / max |
|---|---|---|---|---|---|---|---|
| 0.05-0.20 | 130 | 4.02e-03 / 2.72e-02 | 2.80e-02 | 0 | 1.02e-03 / 2.92e-03 / 3.23e-03 | 0.25 / 2 | 0.00e+00 / 9.47e-05 |
| 0.20-0.50 | 756 | 3.98e-03 / 3.40e-02 | 3.40e-02 | 0 | 9.31e-04 / 2.70e-03 / 3.21e-03 | 0.10 / 2 | 0.00e+00 / 2.40e-04 |
| 0.50-1.00 | 314 | 4.27e-03 / 2.61e-02 | 3.62e-02 | 0 | 7.72e-04 / 2.19e-03 / 2.34e-03 | 0.05 / 2 | 0.00e+00 / 4.08e-04 |
| all | 1200 | 4.06e-03 / 3.40e-02 | 3.62e-02 | 0 | 8.91e-04 / 2.62e-03 / 3.23e-03 | 0.11 / 2 | 0.00e+00 / 4.08e-04 |

largest score error anywhere in the slice: 0.0426 nats

M2 screen (I50 targets: Jaccard >= 0.999, discarded-mass increase <= 1e-4, extra fine samples <= 20%), coarse set, no priors:

| pmax bin | particles | Jaccard min | particles with Jaccard < 0.999 | discarded mass p99 / max | extra samples p99 / max |
|---|---|---|---|---|---|
| 0.05-0.20 | 130 | 0.9808 | 19 | 3.63e-05 / 4.74e-05 | 0.007 / 0.010 |
| 0.20-0.50 | 756 | 0.9310 | 49 | 5.84e-05 / 1.68e-04 | 0.014 / 0.036 |
| 0.50-1.00 | 314 | 0.8571 | 12 | 4.01e-05 / 1.55e-04 | 0.047 / 0.167 |
| all | 1200 | 0.8571 | 80 | 4.74e-05 / 1.68e-04 | 0.018 / 0.167 |

### ./fn: 1200 particles, 96768 coarse entries each; reference posterior pmax median 0.380, 0.999-set size median 48

| pmax bin | particles | score err in sig. set: rms median / max (nats) | err within 30 nats: max | best pose changed | TV median / p99 / max | sig. flips mean / max | flipped mass median / max |
|---|---|---|---|---|---|---|---|
| 0.05-0.20 | 130 | 2.97e-05 / 1.53e-04 | 1.53e-04 | 0 | 9.09e-06 / 1.71e-05 / 1.98e-05 | 0.00 / 0 | 0.00e+00 / 0.00e+00 |
| 0.20-0.50 | 756 | 2.99e-05 / 2.44e-04 | 2.44e-04 | 0 | 8.00e-06 / 2.14e-05 / 3.07e-05 | 0.00 / 0 | 0.00e+00 / 0.00e+00 |
| 0.50-1.00 | 314 | 3.08e-05 / 1.83e-04 | 2.44e-04 | 0 | 5.98e-06 / 1.79e-05 / 2.61e-05 | 0.00 / 0 | 0.00e+00 / 0.00e+00 |
| all | 1200 | 3.02e-05 / 2.44e-04 | 2.44e-04 | 0 | 7.80e-06 / 2.06e-05 / 3.07e-05 | 0.00 / 0 | 0.00e+00 / 0.00e+00 |

largest score error anywhere in the slice: 0.000427 nats

M2 screen (I50 targets: Jaccard >= 0.999, discarded-mass increase <= 1e-4, extra fine samples <= 20%), coarse set, no priors:

| pmax bin | particles | Jaccard min | particles with Jaccard < 0.999 | discarded mass p99 / max | extra samples p99 / max |
|---|---|---|---|---|---|
| 0.05-0.20 | 130 | 1.0000 | 0 | 0.00e+00 / 0.00e+00 | 0.000 / 0.000 |
| 0.20-0.50 | 756 | 1.0000 | 0 | 0.00e+00 / 0.00e+00 | 0.000 / 0.000 |
| 0.50-1.00 | 314 | 1.0000 | 0 | 0.00e+00 / 0.00e+00 | 0.000 / 0.000 |
| all | 1200 | 1.0000 | 0 | 0.00e+00 / 0.00e+00 | 0.000 / 0.000 |

