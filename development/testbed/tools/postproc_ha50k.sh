#!/bin/bash
# Masked gold-standard resolution of a FIX-HA-50K run dir (same postprocess as runs/EMPIAR-10097/baseline-50k-r1/pp). Usage: postproc_ha50k.sh RUN_DIR
set -e
D=$(readlink -f "$1"); DS=/opt/relion-opt-tools/testbed/datasets/EMPIAR-10097/50k
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH
mkdir -p "$D/pp"
/opt/relion-opt-tools/relion-fixed/bin/relion_postprocess --mask "$DS/mask.mrc" --i "$D/run_half1_class001_unfil.mrc" \
  --o "$D/pp/postprocess" --angpix 1.31 --auto_bfac --autob_lowres 10 > "$D/pp/log.txt" 2>&1
echo "$(basename $D) MASKED_RES $(grep -E 'FINAL RESOLUTION' "$D/pp/log.txt" | awk '{print $NF}') BFAC $(grep -E 'apply.*B-factor of' "$D/pp/log.txt" | awk '{print $(NF)}')"
