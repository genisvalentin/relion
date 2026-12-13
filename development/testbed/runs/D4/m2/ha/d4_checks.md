## M2 d4m2_check
k=7 ao=1 log D4M2 iterations=[7, 8] fails=0
it000 order=2 thr=45 movers(file)=0
it001 order=2 thr=45 movers(file)=0
it002 order=2 thr=45 movers(file)=0
it003 order=2 thr=45 movers(file)=0
it004 order=3 thr=22.5 movers(file)=0
it005 order=3 thr=22.5 movers(file)=0
it006 order=3 thr=22.5 movers(file)=0
it007 order=4 thr=11.25 movers(file)=6006 recomputed=6006 equal=True | log mixed=1 movers=6006 (12.01%) dropped=6006 w=6001.5641 passA_s=72.01 passB_s=361.47 ok=True
it008 order=4 thr=11.25 movers(file)=1682 recomputed=1682 equal=True | log mixed=2 movers=1682 (3.36%) dropped=1682 w=1680.8856 passA_s=18.22 passB_s=400.02 ok=True
it009 order=5 thr=5.625 movers(file)=0
it010 order=5 thr=5.625 movers(file)=0
it011 order=5 thr=5.625 movers(file)=0

## MG2 d4m2_check
k=7 ao=1 log D4M2 iterations=[7, 8] fails=0
it000 order=2 thr=45 movers(file)=0
it001 order=2 thr=45 movers(file)=0
it002 order=2 thr=45 movers(file)=0
it003 order=2 thr=45 movers(file)=0
it004 order=3 thr=22.5 movers(file)=0
it005 order=3 thr=22.5 movers(file)=0
it006 order=3 thr=22.5 movers(file)=0
it007 order=4 thr=11.25 movers(file)=6007 recomputed=6007 equal=True | log mixed=1 movers=6007 (12.01%) dropped=6007 w=6002.5663 passA_s=72.85 passB_s=361.41 ok=True
it008 order=4 thr=11.25 movers(file)=1689 recomputed=1689 equal=True | log mixed=2 movers=1689 (3.38%) dropped=1689 w=1687.8755 passA_s=18.07 passB_s=399.11 ok=True
it009 order=5 thr=5.625 movers(file)=0
it010 order=5 thr=5.625 movers(file)=0
it011 order=5 thr=5.625 movers(file)=0
## MG2 d4m2_gate_check
it7: passA gate=off req=5.14286 fine=3.75 | recomputed fine=3.75 gate=off | native D4P3 gate=off fine=1.875 | ok=True
it8: passA gate=off req=4.93151 fine=3.75 | recomputed fine=3.75 gate=off | native D4P3 gate=off fine=1.875 | ok=True
passA gate lines 2 mismatches 0
## MG2 d4m_gate_check
| it | log gate | log req | log fine | model it-1 CurrentResolution (A) | order | adaptive | req (hand) | fine (hand) | gate (hand) | match |
|---|---|---|---|---|---|---|---|---|---|---|
| 4 | off | 6.2069 | 3.75 | 9.863529 | 3 | 1 | 6.2069 | 3.75 | off | yes |
| 5 | off | 5.45455 | 3.75 | 8.598974 | 3 | 1 | 5.45455 | 3.75 | off | yes |
| 6 | off | 5.14286 | 3.75 | 8.179512 | 3 | 1 | 5.14286 | 3.75 | off | yes |
| 7 | off | 5.14286 | 1.875 | 8.179512 | 4 | 1 | 5.14286 | 1.875 | off | yes |
| 8 | off | 4.93151 | 1.875 | 7.79907 | 4 | 1 | 4.93151 | 1.875 | off | yes |
| 9 | off | 5.07042 | 0.9375 | 7.984762 | 5 | 1 | 5.07042 | 0.9375 | off | yes |
| 10 | off | 4.93151 | 0.9375 | 7.79907 | 5 | 1 | 4.93151 | 0.9375 | off | yes |
| 11 | off | 5.07042 | 0.9375 | 7.984762 | 5 | 1 | 5.07042 | 0.9375 | off | yes |
| 12 | off | 5.07042 | 0.9375 | 7.984762 | 4 | 1 | 5.07042 | 1.875 | off | NO |

9 gate lines, 1 mismatches

