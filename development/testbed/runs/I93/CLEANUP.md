# runs/I93 clean-up log

- 2026-12-10 12:25: deleted `runs/I93/q5/bp8dump` (240 BP8 captures, 45 MB + capture-run outputs) after the P2 offline
  replay (`runs/I93/p2/gate-r1.out`: hybrid 1.08-1.18x the table path, parked). Coverage numbers stay in `q5.out`.
- q1-q4 campaigns: maps and non-it002/it003 data STARs removed by each queue after scoring (`removed ... GB` lines in the
  `.out` files); census sqlite exports deleted by `q1.sh`/`q3.sh`; U1 campaign dirs swept with `tools/clean_runs.py`.
- Superseded builds kept until the vault records are committed: `builds/I93a` (S1/S2), `builds/I93b` (P1-BP8, parked),
  `builds/I93c` (V1 alone). `builds/I93e` is the qualified candidate.
- 2026-12-10 12:46: cancelled and deleted a same-session native FIX-BG-L3 run (`q8-native`, rebuilt `builds/BASE-bench`
  from `opt/base`) and a queued L3-MBRIB I93-off bracket (`q9`) after re-reading the user's budget rule (integration
  qualification = one candidate L3 run against the existing controls; no fresh native run, no bracket). Neither produced
  a result.
- 2026-12-10 (after vault commit fc9cd38): `tools/clean_runs.py --apply` on runs/I93 (maps, particle STARs, per-iteration
  model/sampling STARs, nsys sqlite; ~1.8 GB). Receipts, vault artifact paths, optimiser STAR mtimes, logs and tables kept.
  Deleted superseded builds `builds/I93a` (S0/S1/S2 instrumented), `builds/I93b` (P1-BP8, parked), `builds/I93c` (V1 first
  build, superseded by `I93e` = opt/int22 @ b1607906). Kept `builds/I93e`, `builds/INT21`, `builds/INT20`.
- 2026-12-10 15:45: deleted `runs/I93/dbg1` (63 MB; base run 57.5 s exit 0, memcheck attach timed out on the GPU-less leader, no
  finding), `runs/I93/dbg2` (38 MB; A.1 on I93f crashed in the final iteration, `operation not supported on global/shared address
  space`, second pre-fix crash; W.1 with RELION_I93_WAVGACT=0 exit 0; queue stopped after W.1 once the cause was found),
  `runs/I93/q13` and `q13-u1` (3.0 GB; S5 check gate: PSSKIP never engages on FIX-BG-L3, S5 parked). Receipts kept in
  `runs/I93/receipts/` (dbg2-A.1-run.log, q13-C93J-run.log, q13-u1-J93C-run.log); `dbg1.out`, `dbg2.out`, `q13.out` kept.
  Deleted builds `builds/I93f` (pre-fix P1, crash-prone) and `builds/I93h` (S5, parked). Kept `builds/I93g` (candidate
  opt/int23 @ ad90b6dc), `builds/I93e` (opt/int22), `builds/NAT-master` (same-session native control).
- 2026-12-10 (after vault commit 6263a0c): `tools/clean_runs.py --apply --vault …` on runs/I93 (q10/q11/q12 maps, particle STARs,
  per-iteration model/sampling STARs, nsys sqlite; ~1.9 GB). Receipts, vault artifact paths (EXP-I93-EXT), gate files, runmon CSVs,
  iterations.json, logs and tables kept. Builds kept: `I93g` (opt/int23), `I93e` (opt/int22), `NAT-master` (native control).
- 2026-12-10 22:15 (memory-pressure test mem1/mem2): maps and data STARs deleted per arm by the queue; `clean_runs.py --apply` on
  runs/I93/mem1 and mem2 (per-iteration STARs). Kept: run.log, summary.json, memmon.csv, runmon.csv, cache.txt, env.txt,
  optimiser STARs (iteration-wall receipts). `builds/V10-Ada` (opt/int13 rebuilt from tag relion-opt-v10 @ 3b5f1654 for the
  control) reduced to source.sha + executables.sha256; worktree src/wt/V10 removed.
- 2026-12-10 (after vault commit f0d6b88): `builds/I93g` (opt/int23, superseded by opt/int24 = builds/I93i) pared to
  source.sha + executables.sha256; runs/I95 swept with clean_runs.py; runs/I93/q14 swept by its own script.
