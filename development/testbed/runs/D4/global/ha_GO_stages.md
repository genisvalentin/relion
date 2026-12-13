# D4 global-only stage table: ha/GO (builds/D4G, RELION_D4_LADDER_GLOBAL=1)

run dir: `runs/D4/global/ha/GO`; from `refine_report.py table --log-kv D4L` (`runs/D4/reports/ha/tables/global_ha_GO.json`)
own updates only; `wall_own_s` = optimiser.star mtime minus previous; `pdeep_*` = passes >= 5 (aggregated); `event` from the D4L line of that iteration

| iter | stage | v | finest_deg | event | p3_leaves | p4_leaves | pdeep_leaves | pdeep_ms | wall_own_s |
|---|---|---|---|---|---|---|---|---|---|
| it004 | 2 | 2 | 7.5 | none | 0 | 0 | 0 | 0.0 | 59.1 |
| it005 | 2 | 2 | 7.5 | none | 0 | 0 | 0 | 0.0 | 48.2 |
| it006 | 2 | 2 | 7.5 | none | 0 | 0 | 0 | 0.0 | 48.4 |
| it007 | 3 | 3 | 3.75 | S2->S3 | 5117928 | 0 | 0 | 0.0 | 60.6 |
| it008 | 3 | 3 | 3.75 | none | 3580648 | 0 | 0 | 0.0 | 59.5 |
| it009 | 3 | 3 | 3.75 | none | 3311928 | 0 | 0 | 0.0 | 60.6 |
| it010 | 4 | 4 | 1.875 | S3->S4 | 4326792 | 6648712 | 0 | 0.0 | 78.5 |
| it011 | 4 | 4 | 1.875 | none | 3825280 | 5112704 | 0 | 0.0 | 77.2 |
| it012 | 4 | 4 | 1.875 | none | 4004320 | 5156360 | 0 | 0.0 | 76.9 |
| it013 | 4 | 4 | 1.875 | none | 3943256 | 4877248 | 0 | 0.0 | 76.5 |
| it014 | 4 | 4 | 1.875 | global-fine | 4195624 | 5226840 | 0 | 0.0 | 76.4 |

- own updates listed: 11; wall of own updates: 722.0 s
