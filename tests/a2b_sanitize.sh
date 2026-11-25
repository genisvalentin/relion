#!/usr/bin/env bash
# Compute Sanitizer memcheck probes (G3 sub200), each bounded by a timeout. Usage: a2b_sanitize.sh OUTDIR LABEL BUILD NTHREADS [VAR=val ...]
set -uo pipefail
T=/opt/relion-opt-tools/testbed
O=$(realpath -m "$1"); L=$2; B=$3; J=$4; shift 4
d=$O/$L; mkdir -p $d/tmp
for v in ${!RELION_@}; do unset "$v"; done
for e in "$@"; do export "$e"; done
export LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 TMPDIR=$d/tmp
unset GPU_LOCK_ALLOW_BUSY
echo "build=$B $(cat $T/$B/source.sha) j=$J env: $*" > $d/env.txt
flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env RELION_BIN=$T/$B/bin OUTDIR=$d/run SUBSET=sub200 NTHREADS=$J \
  LAUNCH="timeout -s KILL ${A2B_SAN_TIMEOUT:-600} /opt/cuda/current/bin/compute-sanitizer --tool memcheck --leak-check no --print-limit 20 --error-exitcode 99" \
  bash $( [[ ${A2B_SAN_REGIME:-G3} == */* ]] && echo $A2B_SAN_REGIME || echo $T/fixtures/regimes/${A2B_SAN_REGIME:-G3}.sh ) > $d/regime.log 2>&1
echo "$L: $(grep -a -m1 'ERROR SUMMARY' $d/regime.log) $(grep -a EXIT_CODE $d/regime.log) $(grep -a -o 'particles_batched=[0-9]*\|rescored=[0-9]*\|overflow_members=[0-9]*' $d/regime.log | tr '\n' ' ')"
find $d -name '*.mrc*' -delete; rm -rf $d/tmp
