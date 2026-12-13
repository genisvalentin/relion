| run | fork_ckpt | last_it | own_updates | schedule | startup_s | wall_own_s | wall_from_K_s | wall_from_K_vs_first | final_res_A | fsc0143_A | fsc05_A | d0143_A | d05_A | bfactor | ac | sm_mhz |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N | it003 | 17 | 14 | 22222233445566777 | 5.1 | 119.1 | 113.7 | +0.0% | 3.033 | 3.0078 | 3.4829 | +0.0000 | +0.0000 | -52.7 | yes | 2160 |
| N-2 | it003 | 17 | 14 | 22222233445566777 | 4.1 | 121.5 | 116.2 | +2.2% | 3.033 | 3.0068 | 3.4833 | -0.0010 | +0.0004 | -52.8 | yes | 2160 |
| FM99 | it003 | 17 | 14 | 22222233445566777 | 4.6 | 116.3 | 111.1 | -2.3% | 3.033 | 3.0100 | 3.4837 | +0.0022 | +0.0008 | -53.3 | yes | 2160 |
| FM99-2 | it003 | 17 | 14 | 22222233445566777 | 4.8 | 113.5 | 108.4 | -4.7% | 3.033 | 3.0072 | 3.4843 | -0.0006 | +0.0014 | -52.9 | yes | 2160 |
| CS99 | it003 | 19 | 16 | 2222223333445566777 | 3.9 | 133.6 | 128.6 | +13.1% | 3.033 | 3.0114 | 3.4861 | +0.0036 | +0.0032 | -54.2 | yes | 2160 |
| CS95 | it003 | 19 | 16 | 2222223333445566777 | 4.3 | 134.6 | 129.2 | +13.6% | 3.033 | 3.0118 | 3.4879 | +0.0040 | +0.0049 | -53.2 | yes | 2160 |
| FM95 | it003 | 19 | 16 | 2222223334445566777 | 4.9 | 132.5 | 127.3 | +11.9% | 3.033 | 3.0211 | 3.4855 | +0.0133 | +0.0025 | -54.4 | yes | 2160 |
| J95 | it003 | 19 | 16 | 2222223333445566777 | 4.2 | 137.4 | 132.4 | +16.4% | 3.033 | 3.0098 | 3.4863 | +0.0020 | +0.0034 | -53.4 | yes | 2160 |
| CS95-2 | it003 | 19 | 16 | 2222223333445566777 | 4.1 | 135.6 | 130.1 | +14.4% | 3.033 | 3.0117 | 3.4879 | +0.0039 | +0.0049 | -53.2 | yes | 2160 |
| FM95-2 | it003 | 19 | 16 | 2222223334445566777 | 5.1 | 133.8 | 128.5 | +13.0% | 3.033 | 3.0210 | 3.4855 | +0.0132 | +0.0026 | -53.9 | yes | 2160 |
| J95-2 | it003 | 19 | 16 | 2222223333445566777 | 4.7 | 134.4 | 129.2 | +13.6% | 3.033 | 3.0098 | 3.4862 | +0.0020 | +0.0033 | -53.4 | yes | 2160 |

- wall_from_K_s: from it004 to the end (prefix part from the origin run's file times)
- schedule: HEALPix order per iteration it001..last (itNNN_sampling.star); own_updates excludes prefix and checkpoint
- wall_own_s: from the checkpoint rewrite (fork) or it000 to the final joined model, EXCLUDING the fork start-up (startup_s = launch -> checkpoint rewrite, from runmon.csv; an unforked run does not pay it)
- fsc*: corrected post-processed FSC crossings (linear interpolation in 1/A)
- gates (strict / 0.10 Å) are not recomputed here; use the campaign scoring
