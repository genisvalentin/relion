#!/usr/bin/env bash
# Q5b diagnostic (never timing evidence): one FIX-BG-L2 regime (serial relion_refine, --iter 1) fully under nsys with
# CPU sampling (fp stacks), OS-runtime trace and CUDA API backtraces, on a frame-pointer build. No MPI, no capture window
# (a --duration window under MPI killed the followers in prof-1).
# Usage: profile_l2.sh OUTDIR REGIME(L5|G3|...) [BUILD=builds/I52-fp]
set -euo pipefail
T=/opt/relion-opt-tools/testbed; C=$1; R=$2; B=${3:-builds/I52-fp}
if [[ ${4:-} != --locked ]]; then unset GPU_LOCK_ALLOW_BUSY; exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$C" "$R" "$B" --locked; fi
[[ -e $C ]] && { echo exists; exit 2; }
mkdir -p "$C/tmp" "$C/sqltmp"
cp "$T/$B/source.sha" "$C/source.sha"; sha256sum "$T/$B/bin/relion_refine" > "$C/executable.sha256"
for v in ${!RELION_@}; do unset "$v"; done
export RELION_BIN=$T/$B/bin OUTDIR=$C/run TMPDIR=$C/tmp OPENBLAS_NUM_THREADS=1 RELION_CTF_CACHE=1
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export LAUNCH="/opt/cuda/current/bin/nsys profile -t cuda,osrt --sample=process-tree --backtrace=fp --cpuctxsw=process-tree --cudabacktrace=all:0 -f true -o $C/prof"
echo "$LAUNCH" > "$C/launch.txt"
bash $T/fixtures/regimes/$R.sh > "$C/regime.log" 2>&1
grep -q "EXIT_CODE 0" "$C/regime.log"
SQLITE_TMPDIR=$C/sqltmp /opt/cuda/current/bin/nsys export --type sqlite -f true -o "$C/prof.sqlite" "$C/prof.nsys-rep" > /dev/null
find "$C/run" -name '*.mrc' -delete
echo DONE
