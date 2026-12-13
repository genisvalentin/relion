#!/usr/bin/env bash
# I93-P1 crash triage 2: repeat FIX-BG-L3 on builds/I93f: default x6, RELION_I93_WAVGACT=0 x4, RELION_I93_D2CACT=0 x4
# (interleaved); record exit codes and the first CUDA error line. Maps deleted after each run.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m runs/I93/${DBG:-dbg2})
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p "$D"
B=/opt/relion-opt-tools/testbed/builds/${BUILD:-I93f}/bin
run() {  # NAME [ENV=VAL ...]
  local n=$1; shift
  mkdir "$D/$n"
  flock $L env "$@" RELION_BIN=$B OUTDIR="$D/$n" NTHREADS=8 ./gpu_lock.sh bash fixtures/L3.sh > "$D/$n/run.log" 2>&1
  echo "DBG $n $* $(grep -h 'EXIT_CODE\|WALL_SECONDS' $D/$n/run.log | tr '\n' ' ') $(grep -m1 -h 'illegal\|ERROR: an' $D/$n/run.log | cut -c1-160) $(grep -c 'Auto-refine: Iteration' $D/$n/run.log)"
  find "$D/$n" -name '*.mrc' -delete; find "$D/$n" -name '*_data.star' -delete
}
for r in 1 2 3 4; do
  run A.$r
  run W.$r RELION_I93_WAVGACT=0
  run C.$r RELION_I93_D2CACT=0
done
run A.5; run A.6
echo DBG2_DONE
