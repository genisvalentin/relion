#!/usr/bin/env bash
# Final-iteration replay at --pad 2 (from the pad-1 it028 checkpoint; --continue accepts --pad), builds/INTB.
set -uo pipefail
unset TMPDIR
R=/opt/relion-opt-tools/testbed/runs/BIGBOX; O=$R/pad2; mkdir -p $O
until grep -q ALL_DONE /opt/relion-opt-tools/testbed/runs/INTB/campaign.out; do sleep 30; done
OFF="RELION_BB1_CULL=0 RELION_BB2_DLL_CACHE=0 RELION_BB3_SPARSE=0 RELION_BB6_AFFINITY=0 RELION_BB7_BPAGG=0"
gm() { while sleep 2; do nvidia-smi --query-gpu=memory.used,utilization.gpu --format=csv,noheader,nounits; done > $1; }
for x in on-1 off-1; do
  gm $O/$x.gpumem & g=$!
  case $x in off*) PAD=2 bash $R/replay.sh $O/$x INTB plain $OFF;; *) PAD=2 bash $R/replay.sh $O/$x INTB plain;; esac
  kill $g
done
PAD=2 bash $R/replay.sh $O/on-t INTB timers
PAD=2 bash $R/replay.sh $O/on-nsys INTB nsys
echo PAD2_DONE
