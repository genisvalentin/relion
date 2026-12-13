| run | fork_ckpt | last_it | own_updates | schedule | startup_s | wall_own_s | wall_from_K_s | wall_from_K_vs_first | final_res_A | fsc0143_A | fsc05_A | d0143_A | d05_A | bfactor | ac | sm_mhz |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N | it003 | 29 | 26 | 22222222222233333334445566777 | 3.3 | 1908.0 | 1847.4 | +0.0% | 3.798 | 3.7887 | 4.8248 | +0.0000 | +0.0000 | -140.0 | yes | 2160 |
| FM99 | it003 | 29 | 26 | 22222222222233333334445566777 | 3.5 | 1735.6 | 1674.3 | -9.4% | 3.798 | 3.7792 | 4.8213 | -0.0095 | -0.0036 | -141.7 | yes | 2160 |
| N-2 | it003 | 29 | 26 | 22222222222233333334445566777 | 3.5 | 1921.1 | 1863.1 | +0.8% | 3.798 | 3.7816 | 4.8265 | -0.0071 | +0.0017 | -141.1 | yes | 2160 |
| FM99-2 | it003 | 29 | 26 | 22222222222233333334445566777 | 4.0 | 1796.1 | 1735.9 | -6.0% | 3.798 | 3.7875 | 4.8220 | -0.0012 | -0.0028 | -138.9 | yes | 2160 |

- wall_from_K_s: from it004 to the end (prefix part from the origin run's file times)
- schedule: HEALPix order per iteration it001..last (itNNN_sampling.star); own_updates excludes prefix and checkpoint
- wall_own_s: from the checkpoint rewrite (fork) or it000 to the final joined model, EXCLUDING the fork start-up (startup_s = launch -> checkpoint rewrite, from runmon.csv; an unforked run does not pay it)
- fsc*: corrected post-processed FSC crossings (linear interpolation in 1/A)
- gates (strict / 0.10 Å) are not recomputed here; use the campaign scoring
