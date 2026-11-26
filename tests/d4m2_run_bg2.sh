#!/bin/bash
# D4 mover M2 beta-gal extra forks (after run_bg.sh): native continue floor at k, continue from k+1, pass 3 without gate.
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M2/tests; O=$T/runs/D4/mover2/bg; F=$S/d4m_fork.sh
CK=$T/runs/D4/pass3b/bg2/trunk/run/run_it003_optimiser.star
AUTO="--auto_resol_angles --auto_ignore_angles"
run() { echo "[$(date -u +%FT%TZ)] start $2"; bash $F builds/D4M2 "$1" $O/$2 "$3" $AUTO && echo "[$(date -u +%FT%TZ)] done $2" || echo "[$(date -u +%FT%TZ)] FAILED $2"; }
K=$(awk '$1=="_rlnD4Mover2StartIter"{print $2}' $O/m2/run/run_it0*_optimiser.star | tail -1)
run $O/off/run/run_it$(printf %03d $K)_optimiser.star offc$K ""
run $O/m2/run/run_it$(printf %03d $((K+1)))_optimiser.star m2c$((K+1)) "RELION_D4_MOVER2=1"
run $CK mg2ng "RELION_D4_MOVER2=1,RELION_D4_PASS3=1,RELION_D4_PASS3_FROM=4"
echo BG2_DONE
