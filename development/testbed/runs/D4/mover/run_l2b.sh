#!/bin/bash
# D4 mover L2 checks (each a2_runs.sh call takes the bench lock + gpu_lock.sh itself).
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M/tests; O=$T/runs/D4/mover
IN=../runs/D4/mover/inputs   # relative to fixtures/ (common.sh uses $FIX/$SUBSET.star)
# (b) native identity, env unset: D4P3g (base) vs D4M, plus a second base run for the head-vs-head floor
bash $S/a2_runs.sh $O/ident "L5 L4 G3" 1 ref@builds/D4P3g off@builds/D4M ref2@builds/D4P3g
MPI=1 bash $S/a2_runs.sh $O/ident_mpi "L5" 1 ref@builds/D4P3g off@builds/D4M ref2@builds/D4P3g
# (c) movers (NOPRIOR comparator np/np2 with RELION_TEST_PLAN_ON_THE_FLY=1; npn = native precomputed coarse plan) on the L4 local regime (200 particles), per-particle coarse path for every arm (RELION_A2_BATCH=0)
M=RELION_D4_MOVER=1,RELION_D4_MOVER_ALLOW_NONAUTO=1,RELION_A2_BATCH=0
bash $S/a2_runs.sh $O/mover "$S/regimes/L4loc.sh" 1 \
  loc@builds/D4M:SUBSET=$IN/sub200_part,RELION_A2_BATCH=0 \
  all@builds/D4M:SUBSET=$IN/sub200_all,$M,RELION_D4_MOVER_FACTOR=0 \
  part@builds/D4M:SUBSET=$IN/sub200_part,$M \
  loc2@builds/D4M:SUBSET=$IN/sub200_part,RELION_A2_BATCH=0
bash $S/a2_runs.sh $O/mover "$S/regimes/L4np.sh" 1 \
  np@builds/D4M:SUBSET=$IN/sub200_part,RELION_A2_BATCH=0,RELION_TEST_PLAN_ON_THE_FLY=1 \
  np2@builds/D4M:SUBSET=$IN/sub200_part,RELION_A2_BATCH=0,RELION_TEST_PLAN_ON_THE_FLY=1 \
  npn@builds/D4M:SUBSET=$IN/sub200_part,RELION_A2_BATCH=0
echo L2_DONE
