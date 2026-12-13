| Case | Captures | Regimes | K1 cfg | K1 ksplit | Pass | K1~legacy max rel | K1~legacy score−min | K1~K1 max rel | K1~K1 score−min | Note |
|---|---|---|---|---|---|---|---|---|---|---|
| base | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.13e-06 | 0.00173 | 4.3e-07 | 0.000433 | captured call, unmodified |
| T9 | 40 | G2 G3 L4 L5 | 57 | 1–142 | 40/40 | 8.72e-07 | 0.00293 | 5.82e-07 | 0.00195 | first 9 shifts: K1 config 57 (T<=9) |
| T1 | 40 | G2 G3 L4 L5 | 57 | 1–142 | 40/40 | 6.91e-07 | 0.00586 | 3.57e-07 | 0.000977 | one shift |
| Otail | 38 | G2 G3 L4 L5 | 50 | 1–95 | 38/38 | 1.14e-06 | 0.0013 | 4.6e-07 | 0.000196 | O-7 orientations: partial tiles / legacy rest path |
| O1 | 40 | G2 G3 L4 L5 | 50 | 10–95 | 40/40 | 8.49e-07 | 0.00293 | 2.83e-07 | 0.000977 | single orientation |
| Ptail | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.22e-06 | 0.00152 | 5.03e-07 | 0.000118 | P-13 pixels: reduction tail |
| ctf_cutoff | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.25e-06 | 0.00137 | 4.34e-07 | 0.00274 | every 7th pixel: signed CTF just above/below the 1e-8 cutoff |
| corr_zero | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.19e-06 | 0.00045 | 4.45e-07 | 0.000376 | every 11th pixel weight exactly 0 (ctf == 0) |
| scale | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.27e-06 | 0.000882 | 3.12e-07 | 0.00046 | image x1.37 and weights x0.73 (non-unit scale) |
| tie | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.13e-06 | 0.00293 | 4.64e-07 | 0.00293 | last orientation duplicates the best one; shift 1 duplicates shift 0 |

Overall: **PASS**
