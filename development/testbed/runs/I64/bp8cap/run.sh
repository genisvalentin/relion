#!/usr/bin/env bash
# BP8 pair-capacity probe: build tests/bp8_accum.cu from the V11-Ada source (5897ed9d; BP.cuh identical in opt/int16
# 08fa2092), generate synthetic calls (gen.py) and replay each case alone: BB7 tiled twice, BP8, and a double-precision
# host reference. Takes the bench lock and gpu_lock.sh. Launch from the testbed root.
set -eu
T=/opt/relion-opt-tools/testbed; D=$T/runs/I64/bp8cap; SRC=$D/src
NV=/opt/cuda/current/bin/nvcc
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
rm -rf "$SRC"; mkdir -p "$SRC"
git -C $T/src/wt/I86 archive 5897ed9d src tests/bp8_accum.cu | tar -x -C "$SRC"
echo "source 5897ed9d0039444a38ad37890d32153539950e64; nvcc -O3 --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp" > $D/receipt.txt
flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh bash -c "
  $NV -O3 --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp -I $SRC $SRC/tests/bp8_accum.cu -o $D/bp8_accum > $D/build.log 2>&1
  python3 $D/gen.py $D/dumps
  for f in $D/dumps/*.dump; do echo \"## \$(basename \$f)\"; for ny in 1 2; do echo \"# NY=\$ny\"; LD_LIBRARY_PATH=/opt/cuda/current/lib64 $D/bp8_accum \$ny \$f; done; done
" > $D/replay.out 2>&1
sha256sum $D/bp8_accum >> $D/receipt.txt
cat $D/replay.out
rm -rf "$SRC" $D/dumps
echo BP8CAP_DONE
