# D4 global-only ladder — L2b verification after the stage>=6 fix

Build: `builds/D4G`, `source.sha` = `d0c064d294e339f2401982ba83576e1a8327d027` (wp/D4-global, "fresh intermediate
containers per pass for S>=5"), `-O3` + `-march=x86-64-v3` in `src/apps/CMakeFiles/refine_mpi.dir/flags.make`,
sha256 `refine f743cc79...509f483` / `refine_mpi 662e8f27...b64bde` (see `build_d4g2.out`, `builds/D4G/executables.sha256`).

Driver: `runs/D4/global/ver_g2b.sh` (copy of `ver_g2.sh`, `O=runs/D4/global/l2b`), fixture `fixtures/regimes/G2.sh`
(HEALPix 2, oversampling 1, 1 iteration, sub200, 1 thread), both locks held per arm. Raw: `ver_g2b.out`, `<arm>/run.log`.

| arm | env | EXIT_CODE | wall_s | stage | finest_deg | event | p3_leaves | p4_leaves | pdeep_leaves | pdeep_ms | self-test |
|---|---|---|---|---|---|---|---|---|---|---|---|
| g_s4f | LADDER=1 TEST_STAGE=4 FAST_ENUM=1 | 0 | 3.128 | 4 | 1.875 | none | 41920 | 118776 | 0 | 0.0 | n/a (stage 4, no global ladder) |
| g_s5 | GLOBAL=1 TEST_STAGE=5 | 0 | 4.495 | 5 | 0.9375 | none | 41920 | 118776 | 654152 | 133.7 | 50907 checked, 0 mismatches |
| g_s6 | GLOBAL=1 TEST_STAGE=6 | 0 | 6.042 | 6 | 0.46875 | none | 41920 | 118776 | 5075696 | 778.1 | 50907 checked, 0 mismatches |
| g_s7 | GLOBAL=1 TEST_STAGE=7 | 0 | 21.518 | 7 | 0.234375 | none | 41920 | 118776 | 37434224 | 5565.5 | 50907 checked, 0 mismatches |
| g_s8 | GLOBAL=1 TEST_STAGE=8 | 0 | 162.133 | 8 | 0.1171875 | none | 41920 | 118776 | 281737136 | 47738.2 | 50907 checked, 0 mismatches |

Angular-difference summary of g_s4f vs `runs/D4/global/l2/l_s4` (`tools/compare_runs.py`, symmetry C1, 200 particles):

| arm | median | p90 | mean | p95 | max | poses identical |
|---|---|---|---|---|---|---|
| g_s4f vs l_s4 | 0.0000 | 0.0000 | 0.0000 | 0.0000 | 0.0000 | yes (bitwise, all 200) |

Pose counts: 200/200 matched. Positions/shifts identical (0.000 Å); `rlnMaxValueProbDistribution` differs by at most
1.5e-05 and `rlnLogLikeliContribution` by at most 2.4e-05 (same-binary repeat level, cf. `l_s3` vs `l_s3b`).

Previous failure (old build): `runs/D4/global/l2/g_s6/run.log` — `D4L ERROR part_id= 5 child_level= 4 parents= 20
children= 160 leaves= 528 expected 552`, `D4L: child/leaf count does not match the significant parent set`, EXIT_CODE 1.
That is gone at d0c064d2: all stages 5..8 now pass with the same self-test (0 mismatches) and monotone pdeep growth.
