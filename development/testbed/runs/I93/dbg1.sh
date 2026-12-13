#!/usr/bin/env bash
# I93-P1 crash triage (q10 G93.2: illegal memory access in iteration 10, the first global iteration where the per-particle
# coarse path runs next to the A2 GEMM path). 1. one L3 run of builds/I93f (default) that keeps its it009 files;
# 2. --continue from run_it009 under compute-sanitizer memcheck on both followers for one iteration (killed after it010).
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m runs/I93/dbg1)
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p "$D/base" "$D/mc"
hdr() { echo "== $1 $(date +%H:%M:%S)"; }
B=/opt/relion-opt-tools/testbed/builds/I93f/bin
hdr "1. base run"
flock $L env RELION_BIN=$B OUTDIR="$D/base" NTHREADS=8 ./gpu_lock.sh bash fixtures/L3.sh > "$D/base/run.log" 2>&1
grep -h "EXIT_CODE\|WALL_SECONDS\|illegal" "$D/base/run.log"
ls "$D/base" | grep -c it009
hdr "2. memcheck continue from it009 (one iteration)"
cd /workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
flock $L timeout 1500 /opt/relion-opt-tools/testbed/gpu_lock.sh mpirun --allow-run-as-root -n 3 \
  /opt/cuda/current/bin/compute-sanitizer --tool memcheck --print-limit 50 --log-file "$D/mc/memcheck.%p.log" \
  $B/relion_refine_mpi --continue "$D/base/run_it009_optimiser.star" --o "$D/mc/run" --dont_combine_weights_via_disc \
  --pool 30 --j 8 --gpu 0 --iter 10 > "$D/mc/run.log" 2>&1
echo "rc_mc=$?"
cd /opt/relion-opt-tools/testbed
grep -h "ERROR SUMMARY\|Invalid\|illegal" $D/mc/memcheck.*.log | sort | uniq -c | head -20
grep -h -A12 "Invalid" $D/mc/memcheck.*.log | head -60
tail -5 "$D/mc/run.log"
find "$D" -name '*.mrc' -delete
hdr "DBG1_DONE"
