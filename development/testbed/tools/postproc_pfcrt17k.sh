#!/bin/bash
# Masked gold-standard resolution of a FIX-PFCRT-17K run dir. Usage: postproc_pfcrt17k.sh RUN_DIR
set -e
D=$(readlink -f "$1"); DS=/opt/relion-opt-tools/testbed/datasets/EMPIAR-10330
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH
mkdir -p "$D/pp"
/opt/relion-opt-tools/relion-fixed/bin/relion_postprocess --mask "$DS/mask.mrc" --i "$D/run_half1_class001_unfil.mrc" \
  --o "$D/pp/postprocess" --angpix 1.035 --auto_bfac --autob_lowres 10 > "$D/pp/log.txt" 2>&1
echo "$(basename $D) MASKED_RES $(grep -E 'FINAL RESOLUTION' "$D/pp/log.txt" | awk '{print $NF}') BFAC $(grep -E 'apply.*B-factor of' "$D/pp/log.txt" | awk '{print $(NF)}')"
