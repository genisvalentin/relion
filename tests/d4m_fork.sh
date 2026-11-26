#!/usr/bin/env bash
# D4 mover: --continue fork of a beta-gal L3 checkpoint (locks: bench lock + gpu_lock.sh), no scoring.
# Usage: d4m_fork.sh BUILD(builds/X) CKPT_OPTIMISER_STAR OUT_DIR "ENV=VAL,..." [extra relion flags...]
set -euo pipefail
T=/opt/relion-opt-tools/testbed
B=$1; CKPT=$2; D=$3; envs=${4:-}; shift 4 || true; EXTRA="$*"
PROJ=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
test -f "$CKPT"
[[ -e $D ]] && { echo "$D exists" >&2; exit 2; }
mkdir -p "$D/run" "$D/tmp"; cp "$T/$B/source.sha" "$D/source.sha"; echo "$envs" > "$D/arm_env.txt"; echo "$CKPT $EXTRA" > "$D/ckpt.txt"
(cd "$T/$B" && sha256sum -c executables.sha256) > "$D/exe_check.txt"
(
    for v in ${!RELION_@}; do unset "$v"; done
    IFS=',' read -ra kv <<< "$envs"; for x in "${kv[@]}"; do [[ -n $x ]] && export "$x"; done
    unset GPU_LOCK_ALLOW_BUSY
    env | grep '^RELION_' | sort > "$D/env.txt" || true
    cd /tmp && flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" env TMPDIR=$D/tmp OPENBLAS_NUM_THREADS=1 \
        LD_LIBRARY_PATH=/opt/cuda/current/lib64 bash -c "cd $PROJ; t0=\$(date +%s.%N); rc=0; \
        mpirun --allow-run-as-root -n 3 $T/$B/bin/relion_refine_mpi --continue $CKPT --o $D/run/run \
          --dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0 $EXTRA || rc=\$?; \
        echo WALL_SECONDS \$(python3 -c \"print(round(\$(date +%s.%N) - \$t0, 1))\"); echo EXIT_CODE \$rc"
) > "$D/run.log" 2>&1
find "$D/run" -name '*.mrc' ! -name '*_half1_class001.mrc' ! -name '*_half2_class001.mrc' -delete 2>/dev/null || true
grep -q "EXIT_CODE 0" "$D/run.log"
