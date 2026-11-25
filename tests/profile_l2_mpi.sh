#!/usr/bin/env bash
# Q5b diagnostic (never timing evidence): one FIX-BG-L2 regime under MPI n3 (2 followers x j4, the L3 layout) with every
# rank under nsys (CUDA trace + fp sampling, needed for CUDA API backtraces; no capture window), to measure blocking waits under
# realistic GPU contention. Usage: profile_l2_mpi.sh OUTDIR REGIME [BUILD=builds/INT3-fp]
set -euo pipefail
T=/opt/relion-opt-tools/testbed; C=$1; R=$2; B=${3:-builds/INT3-fp}
if [[ ${4:-} != --locked ]]; then unset GPU_LOCK_ALLOW_BUSY; exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$C" "$R" "$B" --locked; fi
[[ -e $C ]] && { echo exists; exit 2; }
mkdir -p "$C/tmp" "$C/sqltmp"
cp "$T/$B/source.sha" "$C/source.sha"; sha256sum "$T/$B/bin/relion_refine_mpi" > "$C/executable.sha256"
for v in ${!RELION_@}; do unset "$v"; done
export RELION_BIN=$T/$B/bin OUTDIR=$C/run TMPDIR=$C/tmp OPENBLAS_NUM_THREADS=1 RELION_EXE=relion_refine_mpi
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export LAUNCH="mpirun --allow-run-as-root -n 3 /opt/cuda/current/bin/nsys profile -t cuda --sample=process-tree --backtrace=fp --cpuctxsw=none --cudabacktrace=all:0 -f true -o $C/r%q{OMPI_COMM_WORLD_RANK}"
echo "$LAUNCH" > "$C/launch.txt"
bash $T/fixtures/regimes/$R.sh > "$C/regime.log" 2>&1
grep -q "EXIT_CODE 0" "$C/regime.log"
for r in 1 2; do SQLITE_TMPDIR=$C/sqltmp /opt/cuda/current/bin/nsys export --type sqlite -f true -o "$C/r$r.sqlite" "$C/r$r.nsys-rep" > /dev/null; done
find "$C/run" -name '*.mrc' -delete
echo DONE
