#!/usr/bin/env bash
# I64: is the BP8-vs-BB7 difference on real head-body calls FMA contraction (coordinate / Hermitian-flip / radius
# decisions computed with different fused multiply-adds)? Replays the 120 captured U1 head-body calls
# (runs/I64/cap-r1/head120) with bp8_accum built normally (runs/I64/bp8cap/bp8_accum) and with nvcc --fmad=false
# (no contraction in either kernel), NY = 1 and 7. Takes both locks; deletes the dumps and the source copy afterwards.
set -eu
T=/opt/relion-opt-tools/testbed; D=$T/runs/I64/fmad-r1; SRC=$D/src; H=$T/runs/I64/cap-r1/head120
NV=/opt/cuda/current/bin/nvcc
for v in ${!RELION_@}; do unset "$v"; done
mkdir -p "$D"; rm -rf "$SRC"; mkdir -p "$SRC"
git -C $T/src/wt/I86 archive 5897ed9d src tests/bp8_accum.cu | tar -x -C "$SRC"
files=$(ls $H/r*.dump.* | sort -t. -k3 -n | tr '\n' ' ')
flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh bash -c "
  $NV -O3 --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp --fmad=false -I $SRC $SRC/tests/bp8_accum.cu -o $D/bp8_accum_nofma > $D/build.log 2>&1
  for ny in 1 7; do
    echo \"## default build, NY=\$ny\"; LD_LIBRARY_PATH=/opt/cuda/current/lib64 $T/runs/I64/bp8cap/bp8_accum \$ny $files | grep -v '^calls'
    echo \"## --fmad=false, NY=\$ny\"; LD_LIBRARY_PATH=/opt/cuda/current/lib64 $D/bp8_accum_nofma \$ny $files | grep -v '^calls'
  done
" > $D/replay.out 2>&1
cat $D/replay.out
rm -rf "$SRC" "$H" $D/bp8_accum_nofma
echo I64_FMAD_DONE
