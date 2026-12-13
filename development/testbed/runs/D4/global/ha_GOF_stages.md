# D4 global-only stage table: ha/GOF (builds/D4G, RELION_D4_LADDER_GLOBAL=1)

run dir: `runs/D4/global/ha/GOF`; from `refine_report.py table --log-kv D4L` (`runs/D4/reports/ha/tables/global_ha_GOF.json`)
own updates only; `wall_own_s` = optimiser.star mtime minus previous; `pdeep_*` = passes >= 5 (aggregated); `event` from the D4L line of that iteration

| iter | stage | v | finest_deg | event | p3_leaves | p4_leaves | pdeep_leaves | pdeep_ms | wall_own_s |
|---|---|---|---|---|---|---|---|---|---|
| it004 | 3 | 3 | 3.75 | S2->S3 | 12742792 | 0 | 0 | 0.0 | 64.7 |
| it005 | 3 | 3 | 3.75 | none | 5217064 | 0 | 0 | 0.0 | 59.4 |
| it006 | 3 | 3 | 3.75 | none | 3557800 | 0 | 0 | 0.0 | 58.9 |
| it007 | 4 | 4 | 1.875 | S3->S4 | 4776184 | 7904752 | 0 | 0.0 | 84.2 |
| it008 | 4 | 4 | 1.875 | none | 3875664 | 5317592 | 0 | 0.0 | 81.8 |
| it009 | 4 | 4 | 1.875 | global-fine | 3736840 | 4740592 | 0 | 0.0 | 79.7 |

- own updates listed: 6; wall of own updates: 428.7 s
