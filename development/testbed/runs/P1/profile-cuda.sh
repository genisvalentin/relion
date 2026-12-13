#!/usr/bin/env bash
# P1 (cuda-only trace): diagnostic (not scored) nsys profile of the current head on beta-gal L3.
# Build: builds/I52 (wp/I52-ctf-evict src = bc7668ed, opt/int3 + I52), cache on. Each MPI rank under nsys.
set -euo pipefail
T=/opt/relion-opt-tools/testbed; C=$T/runs/P1/$1
[[ -e $C ]] && { echo "exists"; exit 2; }
if [[ ${2:-} != --locked ]]; then unset GPU_LOCK_ALLOW_BUSY; exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$1" --locked; fi
mkdir -p "$C/tmp"; cd /
sha256sum -c --quiet $T/runs/I52/build/executables.sha256
cat $T/runs/I52/build/source.sha > "$C/source.sha"
for v in ${!RELION_@}; do unset "$v"; done
export RELION_BIN=$T/builds/I52/bin OUTDIR=$C/run TMPDIR=$C/tmp OPENBLAS_NUM_THREADS=1 RELION_CTF_CACHE=1
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export RANK_WRAPPER="/opt/cuda/current/bin/nsys profile -t cuda --sample=none --cpuctxsw=none -f true -o $C/r%q{OMPI_COMM_WORLD_RANK}"
bash $T/fixtures/L3.sh > "$C/L3.log" 2>&1
grep -q "EXIT_CODE 0" "$C/L3.log"
for r in 0 1 2; do /opt/cuda/current/bin/nsys export --type sqlite -f true -o "$C/r$r.sqlite" "$C/r$r.nsys-rep" > /dev/null; done
bash $T/tools/postproc.sh "$C/run" > "$C/postproc.log"
find "$C/run" -name '*.mrc' -not -path '*/pp/*' -delete   # retention rule (postprocess.star kept)
echo DONE
