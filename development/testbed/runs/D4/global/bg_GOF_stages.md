# D4 global-only stage table: bg/GOF (builds/D4G, RELION_D4_LADDER_GLOBAL=1)

run dir: `runs/D4/global/bg/GOF`; from `refine_report.py table --log-kv D4L` (`runs/D4/reports/bg/tables/global_bg_GOF.json`)
own updates only; `wall_own_s` = optimiser.star mtime minus previous; `pdeep_*` = passes >= 5 (aggregated); `event` from the D4L line of that iteration

| iter | stage | v | finest_deg | event | p3_leaves | p4_leaves | pdeep_leaves | pdeep_ms | wall_own_s |
|---|---|---|---|---|---|---|---|---|---|
| it004 | 3 | 3 | 3.75 | S2->S3 | 211568 | 0 | 0 | 0.0 | 6.9 |
| it005 | 3 | 3 | 3.75 | none | 99648 | 0 | 0 | 0.0 | 5.8 |
| it006 | 3 | 3 | 3.75 | none | 90936 | 0 | 0 | 0.0 | 6.0 |
| it007 | 4 | 4 | 1.875 | S3->S4 | 257696 | 156880 | 0 | 0.0 | 7.4 |
| it008 | 4 | 4 | 1.875 | none | 211304 | 111440 | 0 | 0.0 | 7.4 |
| it009 | 5 | 5 | 0.9375 | S->S+1 | 287432 | 147352 | 139824 | 6075.6 | 8.0 |
| it010 | 5 | 5 | 0.9375 | none | 263344 | 123424 | 110776 | 6151.4 | 8.1 |
| it011 | 6 | 6 | 0.46875 | S->S+1 | 312136 | 145312 | 318232 | 13219.5 | 9.5 |
| it012 | 6 | 6 | 0.46875 | none | 301632 | 133760 | 280152 | 13056.3 | 9.6 |
| it013 | 6 | 6 | 0.46875 | global-fine | 299624 | 133640 | 277440 | 12929.3 | 9.5 |
| it014 | 6 | 6 | 0.46875 | none | 298792 | 136384 | 278960 | 13328.3 | 9.6 |

- own updates listed: 11; wall of own updates: 87.8 s
