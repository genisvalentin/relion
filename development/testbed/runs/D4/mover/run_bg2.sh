#!/bin/bash
# D4 mover BG L3: mover fork from runs/D4/pass3b/bg2/trunk it003 (builds/D4M @ 9acefb04+), then --continue of that fork
# from its own checkpoint CK (first argument) to check that the mover set is reproduced.
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M/tests; O=$T/runs/D4/mover/bg; TR=$T/runs/D4/pass3b/bg2/trunk
mkdir -p $O
if [[ ${1:-} == fork ]]; then
  bash $S/d4m_fork.sh builds/D4M $TR/run/run_it003_optimiser.star $O/mv2 "RELION_D4_MOVER=1" && echo MV2_OK || echo MV2_FAIL
else
  CK=$(printf '%03d' $1)
  bash $S/d4m_fork.sh builds/D4M $O/mv2/run/run_it${CK}_optimiser.star $O/mv2c$CK "RELION_D4_MOVER=1" && echo CONT_OK || echo CONT_FAIL
fi
