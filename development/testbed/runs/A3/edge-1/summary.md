| Case | Captures | Regimes | K1 cfg | K1 ksplit | Pass | K1~legacy max rel | K1~legacy score−min | K1~K1 max rel | K1~K1 score−min | Note |
|---|---|---|---|---|---|---|---|---|---|---|
| base | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.33e-06 | 0.0013 | 4.65e-07 | 0.000433 | captured call, unmodified |
| T9 | 39 | G2 G3 L4 L5 | 57 | 1–142 | 39/39 | 7.75e-07 | 0.00293 | 5.38e-07 | 0.000909 | first 9 shifts: K1 config 57 (T<=9) |
| T1 | 39 | G2 G3 L4 L5 | 57 | 1–142 | 39/39 | 7.57e-07 | 0.00211 | 4.98e-07 | 0.00195 | one shift |
| Otail | 38 | G2 G3 L4 L5 | 50 | 1–95 | 38/38 | 1.22e-06 | 0.00173 | 4.56e-07 | 0.000649 | O-7 orientations: partial tiles / legacy rest path |
| O1 | 39 | G2 G3 L4 L5 | 50 | 10–95 | 39/39 | 9.33e-07 | 0.00284 | 3.33e-07 | 0.000815 | single orientation |
| Ptail | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.14e-06 | 0.00109 | 4.65e-07 | 0.000283 | P-13 pixels: reduction tail |
| ctf_cutoff | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.15e-06 | 0.00205 | 5.06e-07 | 0.00038 | every 7th pixel: signed CTF just above/below the 1e-8 cutoff |
| corr_zero | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.09e-06 | 0.00051 | 4.47e-07 | 0.00027 | every 11th pixel weight exactly 0 (ctf == 0) |
| scale | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.27e-06 | 0.000882 | 4.39e-07 | 0.000278 | image x1.37 and weights x0.73 (non-unit scale) |
| tie | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.22e-06 | 0.00195 | 4.65e-07 | 0.00195 | last orientation duplicates the best one; shift 1 duplicates shift 0 |

Overall: **PASS**
