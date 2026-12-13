#!/bin/bash
# Masked gold-standard resolution of an L3 run dir (job021 flags; mask MaskCreate/job020). Usage: postproc.sh RUN_DIR
set -e
D=$(readlink -f "$1"); P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH
mkdir -p "$D/pp"; cd "$P"
/opt/relion-opt-tools/relion-fixed/bin/relion_postprocess --mask MaskCreate/job020/mask.mrc --i "$D/run_half1_class001_unfil.mrc" \
  --o "$D/pp/postprocess" --angpix 1.244 --auto_bfac --autob_lowres 10 > "$D/pp/log.txt" 2>&1
echo "$(basename $D) MASKED_RES $(grep -E 'FINAL RESOLUTION' "$D/pp/log.txt" | awk '{print $NF}') BFAC $(grep -E 'apply.*B-factor of' "$D/pp/log.txt" | awk '{print $(NF)}')"
