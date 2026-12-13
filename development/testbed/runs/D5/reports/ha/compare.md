| run | fork_ckpt | last_it | own_updates | schedule | startup_s | wall_own_s | wall_from_K_s | wall_from_K_vs_first | final_res_A | fsc0143_A | fsc05_A | d0143_A | d05_A | bfactor | ac | sm_mhz |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N | it003 | 17 | 14 | 22222223333344555 | 3.2 | 1528.9 | 1456.8 | +0.0% | 4.723 | 4.7151 | 6.3321 | +0.0000 | +0.0000 | -226.6 | yes | 2070 |
| N-2 | it003 | 17 | 14 | 22222223333344555 | 2.3 | 1297.9 | 1246.2 | -14.5% | 4.791 | 4.7664 | 6.2945 | +0.0512 | -0.0376 | -229.0 | yes | 1860 |
| FM99 | it003 | 17 | 14 | 22222223333344555 | 2.7 | 1463.7 | 1398.0 | -4.0% | 4.791 | 4.7317 | 6.2773 | +0.0166 | -0.0547 | -223.5 | yes | 2010 |
| FM99-2 | it003 | 18 | 15 | 222222233333444555 | 4.1 | 1337.3 | 1272.1 | -12.7% | 4.791 | 4.7590 | 6.3139 | +0.0438 | -0.0181 | -227.1 | yes | 1920 |
| N-3 | it003 | 18 | 15 | 222222233333444555 | 2.6 | 1310.3 | 1262.1 | -13.4% | 4.791 | 4.7409 | 6.2884 | +0.0258 | -0.0437 | -219.0 | yes | 1890 |
| FM99-3 | it003 | 17 | 14 | 22222223333344555 | 3.7 | 1260.3 | 1209.2 | -17.0% | 4.723 | 4.6952 | 6.3051 | -0.0199 | -0.0269 | -227.3 | yes | 1860 |
| N-4 | it003 | 17 | 14 | 22222223333344555 | 2.4 | 1268.3 | 1214.5 | -16.6% | 4.723 | 4.7178 | 6.3108 | +0.0026 | -0.0213 | -226.2 | yes | 1890 |
| FM99-4 | it003 | 17 | 14 | 22222223333344555 | 3.7 | 1261.1 | 1206.9 | -17.2% | 4.723 | 4.6839 | 6.2890 | -0.0312 | -0.0431 | -222.7 | yes | 1882 |

- wall_from_K_s: from it004 to the end (prefix part from the origin run's file times)
- schedule: HEALPix order per iteration it001..last (itNNN_sampling.star); own_updates excludes prefix and checkpoint
- wall_own_s: from the checkpoint rewrite (fork) or it000 to the final joined model, EXCLUDING the fork start-up (startup_s = launch -> checkpoint rewrite, from runmon.csv; an unforked run does not pay it)
- fsc*: corrected post-processed FSC crossings (linear interpolation in 1/A)
- gates (strict / 0.10 Å) are not recomputed here; use the campaign scoring
