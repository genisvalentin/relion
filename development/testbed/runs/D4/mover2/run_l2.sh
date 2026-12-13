#!/bin/bash
# D4 mover M2 L2 checks (each a2_runs.sh call takes the bench lock + gpu_lock.sh itself).
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M2/tests; O=$T/runs/D4/mover2
IN=../runs/D4/mover/inputs   # relative to fixtures/ (common.sh uses $FIX/$SUBSET.star)
# (a) native identity, switch unset: D4M (base) vs D4M2, plus a second base run for the floor
bash $S/a2_runs.sh $O/ident "L5 L4 G3" 1 ref@builds/D4M off@builds/D4M2 ref2@builds/D4M
MPI=1 bash $S/a2_runs.sh $O/ident_mpi "L5" 1 ref@builds/D4M off@builds/D4M2 ref2@builds/D4M
# (b) forced mixed update on the L4 local regime (order 4, sigma_ang 2.5, 200 particles), pass A at order 3.
#     Comparators: native local (loc/loc2) and native NOPRIOR order 3 (L3np: np3/np3b), coarse plan per particle.
M=RELION_D4_MOVER2=1,RELION_D4_MOVER2_ALLOW_NONAUTO=1,RELION_D4_MOVER2_TEST_ORDER=3
bash $S/a2_runs.sh $O/mix "$S/regimes/L4loc.sh" 1 \
  loc@builds/D4M2:SUBSET=$IN/sub200_part,RELION_A2_BATCH=0 \
  all@builds/D4M2:SUBSET=$IN/sub200_all,$M,RELION_D4_MOVER2_FACTOR=0,RELION_A2_BATCH=0 \
  part@builds/D4M2:SUBSET=$IN/sub200_part,$M,RELION_A2_BATCH=0 \
  loc2@builds/D4M2:SUBSET=$IN/sub200_part,RELION_A2_BATCH=0 \
  allb@builds/D4M2:SUBSET=$IN/sub200_all,$M,RELION_D4_MOVER2_FACTOR=0 \
  partb@builds/D4M2:SUBSET=$IN/sub200_part,$M
bash $S/a2_runs.sh $O/mix "$S/regimes/L3np.sh" 1 \
  np3@builds/D4M2:SUBSET=$IN/sub200_part,RELION_A2_BATCH=0,RELION_TEST_PLAN_ON_THE_FLY=1 \
  np3b@builds/D4M2:SUBSET=$IN/sub200_part,RELION_A2_BATCH=0,RELION_TEST_PLAN_ON_THE_FLY=1 \
  np3a2@builds/D4M2:SUBSET=$IN/sub200_part,RELION_TEST_PLAN_ON_THE_FLY=1 \
  np3a2b@builds/D4M2:SUBSET=$IN/sub200_part,RELION_TEST_PLAN_ON_THE_FLY=1
echo L2_DONE
