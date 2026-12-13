# D4 global-only stage table: bg/GO (builds/D4G, RELION_D4_LADDER_GLOBAL=1)

run dir: `runs/D4/global/bg/GO`; from `refine_report.py table --log-kv D4L` (`runs/D4/reports/bg/tables/global_bg_GO.json`)
own updates only; `wall_own_s` = optimiser.star mtime minus previous; `pdeep_*` = passes >= 5 (aggregated); `event` from the D4L line of that iteration

| iter | stage | v | finest_deg | event | p3_leaves | p4_leaves | pdeep_leaves | pdeep_ms | wall_own_s |
|---|---|---|---|---|---|---|---|---|---|
| it004 | 2 | 2 | 7.5 | none | 0 | 0 | 0 | 0.0 | 6.3 |
| it005 | 2 | 2 | 7.5 | none | 0 | 0 | 0 | 0.0 | 5.0 |
| it006 | 2 | 2 | 7.5 | none | 0 | 0 | 0 | 0.0 | 4.9 |
| it007 | 2 | 2 | 7.5 | none | 0 | 0 | 0 | 0.0 | 5.0 |
| it008 | 2 | 2 | 7.5 | none | 0 | 0 | 0 | 0.0 | 5.0 |
| it009 | 3 | 3 | 3.75 | S2->S3 | 218728 | 0 | 0 | 0.0 | 5.9 |
| it010 | 3 | 3 | 3.75 | none | 148240 | 0 | 0 | 0.0 | 6.1 |
| it011 | 3 | 3 | 3.75 | none | 145144 | 0 | 0 | 0.0 | 6.1 |
| it012 | 4 | 4 | 1.875 | S3->S4 | 270856 | 164536 | 0 | 0.0 | 7.4 |
| it013 | 4 | 4 | 1.875 | none | 223304 | 116776 | 0 | 0.0 | 7.4 |
| it014 | 4 | 4 | 1.875 | none | 222368 | 114960 | 0 | 0.0 | 7.3 |
| it015 | 5 | 5 | 0.9375 | S->S+1 | 312768 | 156952 | 145312 | 6305.9 | 8.1 |
| it016 | 5 | 5 | 0.9375 | none | 291328 | 137032 | 122512 | 6320.2 | 8.3 |
| it017 | 5 | 5 | 0.9375 | none | 290928 | 137400 | 120544 | 6172.7 | 8.1 |
| it018 | 5 | 5 | 0.9375 | none | 296168 | 139832 | 123912 | 6516.5 | 8.3 |
| it019 | 6 | 6 | 0.46875 | S->S+1 | 317928 | 147288 | 336944 | 13148.3 | 9.3 |
| it020 | 6 | 6 | 0.46875 | none | 301472 | 135656 | 287816 | 13604.6 | 9.7 |
| it021 | 6 | 6 | 0.46875 | none | 301960 | 137152 | 285232 | 13271.7 | 9.6 |
| it022 | 6 | 6 | 0.46875 | global-fine | 300136 | 135504 | 278232 | 13231.0 | 9.5 |

- own updates listed: 19; wall of own updates: 137.3 s
