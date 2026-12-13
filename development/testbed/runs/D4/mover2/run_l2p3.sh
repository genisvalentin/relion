#!/bin/bash
# D4 mover M2: pass-A equivalence with pass 3 on (RELION_D4_PASS3=1, test-only non-auto engagement), all movers vs native NOPRIOR order 3.
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M2/tests; O=$T/runs/D4/mover2
IN=../runs/D4/mover/inputs
M=RELION_D4_MOVER2=1,RELION_D4_MOVER2_ALLOW_NONAUTO=1,RELION_D4_MOVER2_TEST_ORDER=3,RELION_D4_MOVER2_FACTOR=0
P=RELION_D4_PASS3=1,RELION_D4_PASS3_ALLOW_NONAUTO=1,RELION_A2_BATCH=0
bash $S/a2_runs.sh $O/mixp3 "$S/regimes/L4loc.sh" 1 allp3@builds/D4M2:SUBSET=$IN/sub200_all,$M,$P
bash $S/a2_runs.sh $O/mixp3 "$S/regimes/L3np.sh" 1 \
  np3p3@builds/D4M2:SUBSET=$IN/sub200_all,$P,RELION_TEST_PLAN_ON_THE_FLY=1 \
  np3p3b@builds/D4M2:SUBSET=$IN/sub200_all,$P,RELION_TEST_PLAN_ON_THE_FLY=1
echo L2P3_DONE
