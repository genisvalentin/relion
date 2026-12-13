#!/usr/bin/env bash
# I64: exact-accumulation test. Re-captures U1 back-projection calls (census arm OCAP, follower 1), builds
# runs/I64/bp8_dacc.cu against the 5897ed9d source (BP.cuh identical to opt/int16) with --fmad=false, and compares
# BB7 (twice), scalar tiled and BP8 against the double accumulation of the same float contributions.
# Dumps, source copy and binary are deleted afterwards. Launch from the testbed root.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I64/dacc-r1; SRC=$D/src; X=$D/bp8_dacc
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p $SRC
git -C src/wt/I88 archive 5897ed9d src | tar -x -C $SRC
hdr "build"
flock $L /opt/cuda/current/bin/nvcc -O3 --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp --fmad=false \
  -I $SRC runs/I64/bp8_dacc.cu -o $X > $D/build.log 2>&1; echo rc_build=$?
[[ -x $X ]] || { cat $D/build.log | head -30; exit 1; }
hdr "capture at U1"
CAP_AT=100 CAP_N=900 CAP_STEP=5 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms OCAP.1
echo rc_cap=$?
du -sh $D/U1-OCAP.1/bp8dump
hdr "replay"
LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh python3 -u runs/I64/daccreplay.py $D/U1-OCAP.1/bp8dump $X $D/replay
rm -rf $D/U1-OCAP.1/bp8dump $SRC $X
python3 tools/clean_runs.py --apply $D
hdr "I64_DACC_DONE"
