| Case | Captures | Regimes | K1 cfg | K1 ksplit | Pass | K1~legacy max rel | K1~legacy score−min | K1~K1 max rel | K1~K1 score−min | Note |
|---|---|---|---|---|---|---|---|---|---|---|
| base | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.13e-06 | 0.00108 | 3.98e-07 | 0.000433 | captured call, unmodified |
| T9 | 40 | G2 G3 L4 L5 | 57 | 1–142 | 40/40 | 9.71e-07 | 0.00391 | 5.06e-07 | 0.000977 | first 9 shifts: K1 config 57 (T<=9) |
| T1 | 40 | G2 G3 L4 L5 | 57 | 1–142 | 40/40 | 6.91e-07 | 0.00586 | 3.98e-07 | 0.00316 | one shift |
| Otail | 38 | G2 G3 L4 L5 | 50 | 1–95 | 38/38 | 1.19e-06 | 0.0013 | 5.04e-07 | 0.000321 | O-7 orientations: partial tiles / legacy rest path |
| O1 | 40 | G2 G3 L4 L5 | 50 | 10–95 | 40/40 | 9.33e-07 | 0.00227 | 3.4e-07 | 0.000816 | single orientation |
| Ptail | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.41e-06 | 0.00131 | 5.02e-07 | 0.000435 | P-13 pixels: reduction tail |
| ctf_cutoff | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.07e-06 | 0.00343 | 4.21e-07 | 0.000385 | every 7th pixel: signed CTF just above/below the 1e-8 cutoff |
| corr_zero | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.08e-06 | 0.000564 | 4.35e-07 | 0.000285 | every 11th pixel weight exactly 0 (ctf == 0) |
| scale | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.33e-06 | 0.000772 | 2.95e-07 | 0.000461 | image x1.37 and weights x0.73 (non-unit scale) |
| tie | 40 | G2 G3 L4 L5 | 50 | 1–95 | 23/40 | 1.09e-06 | 0.00195 | 4.5e-07 | 0.00195 | last orientation duplicates the best one; shift 1 duplicates shift 0 |

Overall: **FAIL**
- G2-rank0-call1.json: case tie failed
- G2-rank0-call4.json: case tie failed
- G2-rank0-call6.json: case tie failed
- L4-rank0-call0.json: case tie failed
- L4-rank0-call2.json: case tie failed
- L4-rank0-call3.json: case tie failed
- L4-rank0-call4.json: case tie failed
- L4-rank0-call5.json: case tie failed
- L4-rank0-call6.json: case tie failed
- L4-rank0-call7.json: case tie failed
- L5-rank1-call0.json: case tie failed
- L5-rank1-call2.json: case tie failed
- L5-rank1-call3.json: case tie failed
- L5-rank1-call4.json: case tie failed
- L5-rank1-call7.json: case tie failed
- L5-rank2-call3.json: case tie failed
- L5-rank2-call6.json: case tie failed
