# D4 pass-ladder verification — `bg:PL-v` and `bg:PLF-v`

Both forks completed with `EXIT_CODE 0` / `rc=0`; run.log and fork logs contain no `REPORT_ERROR`, `D4L ERROR` or `D4L ANOMALY` lines. The `bg:PLF-v` run waited in `flock /tmp/relion-opt-build-or-bench.lock` from 23:32:01Z to ~23:53Z behind another agent's run (expected; no lock bypassed); the timed region itself is 109.9 s.

## Chain output (`ladder/chain_bg.out`, verbatim)

```
[2026-11-26T23:28:02Z] start bg/PL-v envs=[RELION_D4_LADDER=1,RELION_D4_LADDER_DUMP=/opt/relion-opt-tools/testbed/runs/D4/ladder/bg/dump_PL] flags=[--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0]
[2026-11-26T23:32:01Z] done bg/PL-v rc=0
[2026-11-26T23:32:01Z] start bg/PLF-v envs=[RELION_D4_LADDER=1] flags=[--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0 --auto_resol_angles --auto_ignore_angles]
[2026-11-26T23:59:34Z] done bg/PLF-v rc=0
```

## 1. Geometry check on the PL-v debug dump

`python3 check_geo.py /opt/relion-opt-tools/testbed/runs/D4/ladder/bg/dump_PL` (full output, verbatim):

```
files=192 tol_deg=0.001
geo3: lines=12288 parent_idx!=parent_ang=0 psi_outside=0 enum>tol=0 max_enum_deg=2e-06
geo4: lines=49152 parent_idx!=parent_ang=0 psi_outside=0 enum>tol=0 max_enum_deg=2e-06
leaf-count mismatches: 0
PASS
```

## 2. Per-run detail

### bg/PL-v

`bg/PL-v` — binary `builds/D4L/bin/relion_refine_mpi` (build sha `274fc274c366be4645779cf38f974bafc6e2ae0b`), `--continue` from `runs/D4/pass3b/bg2/trunk/run/run_it003_optimiser.star`.

- updates (own iterations with `run_it<NNN>_optimiser.star`): **27** (it004..it030); iterations announced in log: it4..it31 (28 lines; the last announced iteration left no checkpoint)
- total wall: **201.8 s** (`WALL_SECONDS` in run.log / fork log; suffix from it003)
- sum of per-update optimiser-mtime deltas (it004..it030): 176.9 s

Per-update table (wall s = mtime difference of consecutive `run_it<NNN>_optimiser.star`; rows it000..it003 are the restored trunk checkpoint prefix):

| iter | rlnCurrentResolution | healpix order | local searches | wall s | stage | v | finest | event | p3_ms | p4_ms |
|---|---|---|---|---|---|---|---|---|---|---|
| 0 | inf | 2 | n/a | — | — | — | — | — | — | — |
| 1 | 53.077332 | 2 | n/a | — (ckpt) | — | — | — | — | — | — |
| 2 | 12.738560 | 2 | n/a | — (ckpt) | — | — | — | — | — | — |
| 3 | 9.952000 | 2 | n/a | — (ckpt) | — | — | — | — | — | — |
| 4 | 9.098971 | 2 | no | 5.1 | 2 | 2 | 7.5 | none | 0.0 | 0.0 |
| 5 | 9.366588 | 2 | no | 5.0 | 2 | 2 | 7.5 | none | 0.0 | 0.0 |
| 6 | 9.098971 | 2 | no | 4.9 | 2 | 2 | 7.5 | none | 0.0 | 0.0 |
| 7 | 8.846222 | 2 | no | 4.9 | 2 | 2 | 7.5 | none | 0.0 | 0.0 |
| 8 | 9.098971 | 2 | no | 4.9 | 2 | 2 | 7.5 | none | 0.0 | 0.0 |
| 9 | 7.767415 | 2 | no | 5.8 | 3 | 3 | 3.75 | S2->S3 | 5484.0 | 0.0 |
| 10 | 7.767415 | 2 | no | 6.0 | 3 | 3 | 3.75 | none | 5688.8 | 0.0 |
| 11 | 7.767415 | 2 | no | 6.0 | 3 | 3 | 3.75 | none | 5649.4 | 0.0 |
| 12 | 7.582476 | 2 | no | 7.2 | 4 | 4 | 1.875 | S3->S4 | 6210.8 | 6565.6 |
| 13 | 7.582476 | 2 | no | 7.2 | 4 | 4 | 1.875 | none | 6101.0 | 6458.6 |
| 14 | 7.582476 | 2 | no | 7.2 | 4 | 4 | 1.875 | none | 6030.4 | 6392.3 |
| 15 | 6.634667 | 4 | yes | 6.4 | 2 | 4 | 1.875 | S4->local | 0.0 | 0.0 |
| 16 | 6.634667 | 4 | yes | 5.8 | 2 | 4 | 1.875 | none | 0.0 | 0.0 |
| 17 | 6.634667 | 4 | yes | 5.8 | 2 | 4 | 1.875 | none | 0.0 | 0.0 |
| 18 | 6.634667 | 4 | yes | 5.8 | 2 | 4 | 1.875 | none | 0.0 | 0.0 |
| 19 | 4.825212 | 5 | yes | 6.7 | 2 | 5 | 0.9375 | none | 0.0 | 0.0 |
| 20 | 4.825212 | 5 | yes | 6.5 | 2 | 5 | 0.9375 | none | 0.0 | 0.0 |
| 21 | 4.825212 | 5 | yes | 6.5 | 2 | 5 | 0.9375 | none | 0.0 | 0.0 |
| 22 | 4.825212 | 5 | yes | 6.5 | 2 | 5 | 0.9375 | none | 0.0 | 0.0 |
| 23 | 4.825212 | 5 | yes | 6.5 | 2 | 5 | 0.9375 | none | 0.0 | 0.0 |
| 24 | 4.615420 | 6 | yes | 7.0 | 2 | 6 | 0.46875 | none | 0.0 | 0.0 |
| 25 | 4.615420 | 6 | yes | 7.2 | 2 | 6 | 0.46875 | none | 0.0 | 0.0 |
| 26 | 4.615420 | 6 | yes | 7.2 | 2 | 6 | 0.46875 | none | 0.0 | 0.0 |
| 27 | 4.615420 | 7 | yes | 10.0 | 2 | 7 | 0.234375 | none | 0.0 | 0.0 |
| 28 | 4.615420 | 7 | yes | 9.9 | 2 | 7 | 0.234375 | none | 0.0 | 0.0 |
| 29 | 4.615420 | 7 | yes | 10.0 | 2 | 7 | 0.234375 | none | 0.0 | 0.0 |
| 30 | 4.615420 | 7 | yes | 10.0 | 2 | 7 | 0.234375 | none | 0.0 | 0.0 |

`D4L` lines in run.log (verbatim, 28 lines; `D4L ANOMALY` count = 0):

```
 D4L iter=4 stage=2 v=2 finest=7.5 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=5 stage=2 v=2 finest=7.5 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=6 stage=2 v=2 finest=7.5 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=7 stage=2 v=2 finest=7.5 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=8 stage=2 v=2 finest=7.5 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=9 stage=3 v=3 finest=3.75 event=S2->S3 p3_parents=5207 p3_children=41656 p3_leaves=218744 p3_ms=5484.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=4501 sig2=27343 sig3=0
 D4L iter=10 stage=3 v=3 finest=3.75 event=none p3_parents=4931 p3_children=39448 p3_leaves=148176 p3_ms=5688.8 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=4501 sig2=18522 sig3=0
 D4L iter=11 stage=3 v=3 finest=3.75 event=none p3_parents=4997 p3_children=39976 p3_leaves=145224 p3_ms=5649.4 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=4501 sig2=18153 sig3=0
 D4L iter=12 stage=4 v=4 finest=1.875 event=S3->S4 p3_parents=5010 p3_children=40080 p3_leaves=269352 p3_ms=6210.8 p4_parents=5504 p4_children=44032 p4_leaves=164064 p4_ms=6565.6 particles=4501 sig2=33669 sig3=20508
 D4L iter=13 stage=4 v=4 finest=1.875 event=none p3_parents=4933 p3_children=39464 p3_leaves=223208 p3_ms=6101.0 p4_parents=5227 p4_children=41816 p4_leaves=116664 p4_ms=6458.6 particles=4501 sig2=27901 sig3=14583
 D4L iter=14 stage=4 v=4 finest=1.875 event=none p3_parents=4927 p3_children=39416 p3_leaves=221816 p3_ms=6030.4 p4_parents=5177 p4_children=41416 p4_leaves=114248 p4_ms=6392.3 particles=4501 sig2=27727 sig3=14281
 D4L iter=15 stage=2 v=4 finest=1.875 event=S4->local p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=16 stage=2 v=4 finest=1.875 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=17 stage=2 v=4 finest=1.875 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=18 stage=2 v=4 finest=1.875 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=19 stage=2 v=5 finest=0.9375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=20 stage=2 v=5 finest=0.9375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=21 stage=2 v=5 finest=0.9375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=22 stage=2 v=5 finest=0.9375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=23 stage=2 v=5 finest=0.9375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=24 stage=2 v=6 finest=0.46875 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=25 stage=2 v=6 finest=0.46875 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=26 stage=2 v=6 finest=0.46875 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=27 stage=2 v=7 finest=0.234375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=28 stage=2 v=7 finest=0.234375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=29 stage=2 v=7 finest=0.234375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=30 stage=2 v=7 finest=0.234375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=31 stage=2 v=7 finest=0.234375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
```

### bg/PLF-v

`bg/PLF-v` — binary `builds/D4L/bin/relion_refine_mpi` (build sha `274fc274c366be4645779cf38f974bafc6e2ae0b`), `--continue` from `runs/D4/pass3b/bg2/trunk/run/run_it003_optimiser.star`.

- updates (own iterations with `run_it<NNN>_optimiser.star`): **13** (it004..it016); iterations announced in log: it4..it17 (14 lines; the last announced iteration left no checkpoint)
- total wall: **109.9 s** (`WALL_SECONDS` in run.log / fork log; suffix from it003)
- sum of per-update optimiser-mtime deltas (it004..it016): 85.0 s

Per-update table (wall s = mtime difference of consecutive `run_it<NNN>_optimiser.star`; rows it000..it003 are the restored trunk checkpoint prefix):

| iter | rlnCurrentResolution | healpix order | local searches | wall s | stage | v | finest | event | p3_ms | p4_ms |
|---|---|---|---|---|---|---|---|---|---|---|
| 0 | inf | 2 | n/a | — | — | — | — | — | — | — |
| 1 | 53.077332 | 2 | n/a | — (ckpt) | — | — | — | — | — | — |
| 2 | 12.738560 | 2 | n/a | — (ckpt) | — | — | — | — | — | — |
| 3 | 9.952000 | 2 | n/a | — (ckpt) | — | — | — | — | — | — |
| 4 | 8.165744 | 2 | no | 5.7 | 3 | 3 | 3.75 | S2->S3 | 5107.1 | 0.0 |
| 5 | 7.767415 | 2 | no | 5.8 | 3 | 3 | 3.75 | none | 5294.5 | 0.0 |
| 6 | 7.767415 | 2 | no | 5.8 | 3 | 3 | 3.75 | none | 5300.8 | 0.0 |
| 7 | 7.582476 | 2 | no | 7.2 | 4 | 4 | 1.875 | S3->S4 | 6203.6 | 6447.6 |
| 8 | 7.582476 | 2 | no | 7.2 | 4 | 4 | 1.875 | none | 6120.6 | 6437.6 |
| 9 | 6.634667 | 4 | yes | 6.1 | 2 | 4 | 1.875 | S4->local | 0.0 | 0.0 |
| 10 | 6.634667 | 4 | yes | 5.5 | 2 | 4 | 1.875 | none | 0.0 | 0.0 |
| 11 | 4.825212 | 5 | yes | 6.8 | 2 | 5 | 0.9375 | none | 0.0 | 0.0 |
| 12 | 4.825212 | 5 | yes | 6.6 | 2 | 5 | 0.9375 | none | 0.0 | 0.0 |
| 13 | 4.615420 | 6 | yes | 6.9 | 2 | 6 | 0.46875 | none | 0.0 | 0.0 |
| 14 | 4.615420 | 6 | yes | 7.1 | 2 | 6 | 0.46875 | none | 0.0 | 0.0 |
| 15 | 4.615420 | 7 | yes | 10.0 | 2 | 7 | 0.234375 | none | 0.0 | 0.0 |
| 16 | 4.615420 | 7 | yes | 9.9 | 2 | 7 | 0.234375 | none | 0.0 | 0.0 |

`D4L` lines in run.log (verbatim, 14 lines; `D4L ANOMALY` count = 0):

```
 D4L iter=4 stage=3 v=3 finest=3.75 event=S2->S3 p3_parents=5778 p3_children=46224 p3_leaves=211552 p3_ms=5107.1 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=4501 sig2=26444 sig3=0
 D4L iter=5 stage=3 v=3 finest=3.75 event=none p3_parents=5039 p3_children=40312 p3_leaves=99704 p3_ms=5294.5 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=4501 sig2=12463 sig3=0
 D4L iter=6 stage=3 v=3 finest=3.75 event=none p3_parents=5001 p3_children=40008 p3_leaves=90920 p3_ms=5300.8 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=4501 sig2=11365 sig3=0
 D4L iter=7 stage=4 v=4 finest=1.875 event=S3->S4 p3_parents=5011 p3_children=40088 p3_leaves=257904 p3_ms=6203.6 p4_parents=5471 p4_children=43768 p4_leaves=156584 p4_ms=6447.6 particles=4501 sig2=32238 sig3=19573
 D4L iter=8 stage=4 v=4 finest=1.875 event=none p3_parents=4913 p3_children=39304 p3_leaves=211152 p3_ms=6120.6 p4_parents=5222 p4_children=41776 p4_leaves=111472 p4_ms=6437.6 particles=4501 sig2=26394 sig3=13934
 D4L iter=9 stage=2 v=4 finest=1.875 event=S4->local p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=10 stage=2 v=4 finest=1.875 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=11 stage=2 v=5 finest=0.9375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=12 stage=2 v=5 finest=0.9375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=13 stage=2 v=6 finest=0.46875 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=14 stage=2 v=6 finest=0.46875 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=15 stage=2 v=7 finest=0.234375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=16 stage=2 v=7 finest=0.234375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
 D4L iter=17 stage=2 v=7 finest=0.234375 event=none p3_parents=0 p3_children=0 p3_leaves=0 p3_ms=0.0 p4_parents=0 p4_children=0 p4_leaves=0 p4_ms=0.0 particles=0 sig2=0 sig3=0
```

## 3. Scoring / gate output produced by the fork harness

`bg/<name>.fork.log` (verbatim, complete file; identical to the line appended to `bg/summary.md`):

PL-v:

```
| PL-v | 27 | 222222222224444555556667777 | 201.8 (suffix) | 2.989 | 3.495 | 0.5005 | -0.0212 | +0.0015 | +0.0035 | PASS | FAIL |
```

PLF-v:

```
| PLF-v | 13 | 2222244556677 | 109.9 (suffix) | 3.006 | 3.490 | 0.4968 | -0.0037 | -0.0036 | -0.0003 | PASS | PASS |
```

`bg/summary.md` (verbatim, both rows):

```
| PL-v | 27 | 222222222224444555556667777 | 201.8 (suffix) | 2.989 | 3.495 | 0.5005 | -0.0212 | +0.0015 | +0.0035 | PASS | FAIL |
| PLF-v | 13 | 2222244556677 | 109.9 (suffix) | 3.006 | 3.490 | 0.4968 | -0.0037 | -0.0036 | -0.0003 | PASS | PASS |
```

`bg/PL-v/postproc.txt` / `bg/PLF-v/postproc.txt` (verbatim):

```
run MASKED_RES 3.00438 BFAC
```
```
run MASKED_RES 3.03299 BFAC
```

Column order printed by `d4p3_fork.sh` (single row, `tee -a bg/summary.md`):

`| run | updates | healpix schedule | wall (suffix) | masked 0.143 Å | masked 0.5 Å | meanFSC[60:120] | Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 gate | strict gate |`
comparison against `/opt/relion-opt-tools/testbed/runs/INT3/verify-default-1/default/run`
(gate rule in `relopt/artifacts.py::fsc_gate`: 0.10 = grid match and |Δ0.143|,|Δ0.5| ≤ 0.10;
strict = |Δ0.143|,|Δ0.5| ≤ 0.02 and |ΔmeanFSC[60:120]| ≤ 0.005).

- frozen reference `runs/INT3/verify-default-1/default/run`: 0.143 = 3.0098 Å, 0.5 = 3.4937 Å, meanFSC[60:120] = 0.4970
- gate outcome as printed: PL-v `0.10 PASS / strict FAIL` (Δ0.143 = -0.0212, |Δ| > 0.02); PLF-v `0.10 PASS / strict PASS`
- re-running `relopt.artifacts.fsc_metrics` / `fsc_gate` on the final maps reproduces the two rows exactly: PL-v 2.9886 / 3.4952 / 0.5005 Å, Δ -0.0212 / +0.0015 / +0.0035; PLF-v 3.0061 / 3.4901 / 0.4968 Å, Δ -0.0037 / -0.0036 / -0.0003

## 4. Native reference `fl/bg/N2` (comparison)

### Per-update detail and totals

`runs/D4/fl/bg/N2` — binary `builds/D4M2/bin/relion_refine_mpi` (source `504013701fe84f33243e9c91a7c9791c16508a53`), `--continue` from the same trunk `run_it003_optimiser.star`; flags `--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0` (no `--auto_resol_angles --auto_ignore_angles`, no DUMP).

- updates: **17** (it004..it020); iterations announced: it4..it21 (18 lines; the last announced iteration left no checkpoint)
- total wall: **132.8 s**
- sum of per-update optimiser-mtime deltas (it004..it020): 108.8 s
- `D4L` lines in run.log: 0 (this build does not emit them) — stage/p3_ms/p4_ms not available for N2

| iter | rlnCurrentResolution | healpix order | local searches | wall s | stage | v | finest | event | p3_ms | p4_ms |
|---|---|---|---|---|---|---|---|---|---|---|
| 0 | inf | 2 | n/a | — | — | — | — | — | — | — |
| 1 | 53.077332 | 2 | n/a | — (ckpt) | — | — | — | — | — | — |
| 2 | 12.738560 | 2 | n/a | — (ckpt) | — | — | — | — | — | — |
| 3 | 9.952000 | 2 | n/a | — (ckpt) | — | — | — | — | — | — |
| 4 | 9.098971 | 2 | no | 5.0 | — | — | — | — | — | — |
| 5 | 9.366588 | 2 | no | 5.0 | — | — | — | — | — | — |
| 6 | 9.098971 | 2 | no | 4.9 | — | — | — | — | — | — |
| 7 | 8.846222 | 2 | no | 4.9 | — | — | — | — | — | — |
| 8 | 9.098971 | 2 | no | 5.0 | — | — | — | — | — | — |
| 9 | 7.582476 | 3 | no | 7.1 | — | — | — | — | — | — |
| 10 | 7.582476 | 3 | no | 8.5 | — | — | — | — | — | — |
| 11 | 6.634667 | 4 | yes | 5.1 | — | — | — | — | — | — |
| 12 | 6.634667 | 4 | yes | 5.4 | — | — | — | — | — | — |
| 13 | 4.825212 | 5 | yes | 6.6 | — | — | — | — | — | — |
| 14 | 4.615420 | 5 | yes | 6.4 | — | — | — | — | — | — |
| 15 | 4.615420 | 5 | yes | 6.6 | — | — | — | — | — | — |
| 16 | 4.615420 | 6 | yes | 7.1 | — | — | — | — | — | — |
| 17 | 4.615420 | 6 | yes | 7.0 | — | — | — | — | — | — |
| 18 | 4.615420 | 7 | yes | 9.8 | — | — | — | — | — | — |
| 19 | 4.615420 | 7 | yes | 9.8 | — | — | — | — | — | — |
| 20 | 4.615420 | 7 | yes | 9.7 | — | — | — | — | — | — |

N2 scoring, recomputed now on this directory with `relopt.artifacts.fsc_metrics` / `fsc_gate` against the same frozen reference (`runs/INT3/verify-default-1/default/run`: 0.143 = 3.0098 Å, 0.5 = 3.4937 Å, meanFSC[60:120] = 0.4970):

- 0.143 = 3.0102 Å, 0.5 = 3.4940 Å, meanFSC[60:120] = 0.4973; Δ0.143 = +0.0004, Δ0.5 = +0.0003, ΔmeanFSC = +0.0003 → **0.10 PASS / strict PASS**

Pre-existing harness row for N2 in `runs/D4/fl/bg/summary.md` (verbatim; that directory has no `N2.fork.log` of its own, so this row could not be regenerated here):

```
| N2 | 20 | 22222222334455566777 | 132.8 | +0.0% | 88.2 | +0.0% | 3.010 | 3.494 | 0.4973 | -0.0003 | +0.0006 | +0.0000 | PASS | PASS | +0.0004 | +0.0003 | +0.0003 | PASS | PASS | +0.0000 | +0.0000 | +0.0000 | PASS | PASS |
```
Note: that quoted row reports 20 updates / schedule `22222222334455566777`, while the current `fl/bg/N2/inventory/trajectory.json` holds 18 entries (it003 + 17 own iterations) with schedule `22222334455566777` and the run.log/optimiser files end at it020; the quoted row's deltas also differ in the 4th decimal from the recomputation above.

