#!/usr/bin/env bash
# --pad 1.5 feasibility at box 360 (final-iteration replay) on builds/PADF (= v6 + float --pad on --continue).
set -uo pipefail
unset TMPDIR
R=/opt/relion-opt-tools/testbed/runs/BIGBOX; O=$R/pad15
rm -rf $O; mkdir -p $O
bash $R/build_padf.sh 2>&1 | tail -2
for spec in p15-1:1.5 p10-1:1 p15-2:1.5 p10-2:1; do
  x=${spec%%:*}; pad=${spec#*:}
  ( while sleep 2; do nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits; done ) > $O/$x.gpumem 2>&1 &
  g=$!
  PAD=$pad bash $R/replay.sh $O/$x PADF plain
  kill $g
  echo "$x pad=$pad peak_MiB=$(sort -n $O/$x.gpumem | tail -1) padding_in_model=$(grep -a _rlnPaddingFactor $O/$x/run_model.star | awk '{print $2}')"
done
echo PAD15_DONE
