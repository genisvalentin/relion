#!/bin/bash
# D4 mover BG L3 forks from runs/D4/pass3b/bg2/trunk it003 (native trunk, D4P3d; restart parity fixed in D4P3f+).
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M/tests; O=$T/runs/D4/mover/bg; TR=$T/runs/D4/pass3b/bg2/trunk
mkdir -p $O
bash $S/d4m_fork.sh builds/D4M $TR/run/run_it003_optimiser.star $O/mv1 "RELION_D4_MOVER=1" && echo MV1_OK || echo MV1_FAIL
bash $S/d4m_fork.sh builds/D4M $TR/run/run_it003_optimiser.star $O/gate "RELION_D4_PASS3=1,RELION_D4_PASS3_FROM=4,RELION_D4_PASS3_GATE=resol" && echo GATE_OK || echo GATE_FAIL
echo BG_DONE
