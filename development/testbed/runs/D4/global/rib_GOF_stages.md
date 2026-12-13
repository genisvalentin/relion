# D4 global-only stage table: rib/GOF (builds/D4G, RELION_D4_LADDER_GLOBAL=1)

run dir: `runs/D4/global/rib/GOF`; from `refine_report.py table --log-kv D4L` (`runs/D4/reports/rib/tables/global_rib_GOF.json`)
own updates only; `wall_own_s` = optimiser.star mtime minus previous; `pdeep_*` = passes >= 5 (aggregated); `event` from the D4L line of that iteration

| iter | stage | v | finest_deg | event | p3_leaves | p4_leaves | pdeep_leaves | pdeep_ms | wall_own_s |
|---|---|---|---|---|---|---|---|---|---|
| it004 | 3 | 3 | 3.75 | S2->S3 | 4692832 | 0 | 0 | 0.0 | 67.3 |
| it005 | 3 | 3 | 3.75 | none | 1500312 | 0 | 0 | 0.0 | 48.1 |
| it006 | 4 | 4 | 1.875 | S3->S4 | 2028736 | 1345128 | 0 | 0.0 | 58.8 |
| it007 | 4 | 4 | 1.875 | none | 1546792 | 859704 | 0 | 0.0 | 60.9 |
| it008 | 4 | 4 | 1.875 | none | 1426032 | 769200 | 0 | 0.0 | 62.6 |
| it009 | 5 | 5 | 0.9375 | S->S+1 | 2044512 | 1159608 | 1184288 | 48322.2 | 64.6 |
| it010 | 5 | 5 | 0.9375 | none | 1929512 | 987288 | 916832 | 52552.9 | 65.8 |
| it011 | 6 | 6 | 0.46875 | S->S+1 | 2845120 | 1310832 | 3237992 | 133470.4 | 91.5 |
| it012 | 6 | 6 | 0.46875 | none | 2675560 | 1180360 | 2744200 | 136468.3 | 93.0 |
| it013 | 7 | 7 | 0.234375 | S->S+1 | 2213360 | 1137808 | 8300880 | 234957.7 | 117.4 |
| it014 | 7 | 7 | 0.234375 | none | 2223488 | 1098112 | 7259960 | 228300.6 | 115.0 |
| it015 | 7 | 7 | 0.234375 | global-fine | 2177232 | 1074272 | 6800696 | 223213.2 | 112.5 |

- own updates listed: 12; wall of own updates: 957.4 s
