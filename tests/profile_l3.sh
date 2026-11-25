#!/usr/bin/env bash
# Q5b diagnostic (never timing evidence): FIX-BG-L3 under nsys with CPU sampling (fp stacks) and CUDA API
# backtraces, on a frame-pointer build. Captures a mid-run window per rank to bound data size.
# Usage: profile_l3.sh OUTDIR [BUILD=builds/I52-fp] [DELAY_S=150] [DURATION_S=45]
set -euo pipefail
T=/opt/relion-opt-tools/testbed; C=$1; B=${2:-builds/I52-fp}; DL=${3:-150}; DU=${4:-45}
if [[ ${5:-} != --locked ]]; then unset GPU_LOCK_ALLOW_BUSY; exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$C" "$B" "$DL" "$DU" --locked; fi
[[ -e $C ]] && { echo exists; exit 2; }
mkdir -p "$C/tmp" "$C/sqltmp"; cd /
cp "$T/$B/source.sha" "$C/source.sha"; sha256sum "$T/$B/bin/relion_refine_mpi" > "$C/executable.sha256"
for v in ${!RELION_@}; do unset "$v"; done
export RELION_BIN=$T/$B/bin OUTDIR=$C/run TMPDIR=$C/tmp OPENBLAS_NUM_THREADS=1 RELION_CTF_CACHE=1
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export RANK_WRAPPER="/opt/cuda/current/bin/nsys profile -t cuda,osrt --sample=process-tree --backtrace=fp --cpuctxsw=process-tree --cudabacktrace=all:0 --delay=$DL --duration=$DU --kill=none -f true -o $C/r%q{OMPI_COMM_WORLD_RANK}"
echo "$RANK_WRAPPER" > "$C/wrapper.txt"
bash $T/fixtures/L3.sh > "$C/L3.log" 2>&1
grep -q "EXIT_CODE 0" "$C/L3.log"
for r in 1 2; do SQLITE_TMPDIR=$C/sqltmp /opt/cuda/current/bin/nsys export --type sqlite -f true -o "$C/r$r.sqlite" "$C/r$r.nsys-rep" > /dev/null; done
find "$C/run" -name '*.mrc' -delete
echo DONE
