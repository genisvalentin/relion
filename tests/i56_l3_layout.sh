#!/usr/bin/env bash
# I56 layout x code test on FIX-BG-L3 (n3), same binary. Arms "name:NTHREADS:ENV=VAL[,ENV=VAL]".
# Per run, inside the bench lock + gpu_lock: cgroup cpu.stat before/after, per-rank getrusage (i56_rankwrap.py via the
# fixture's RANK_WRAPPER), nvidia-smi memory.used sampling (1 s). Then d0 inventory, postproc and the FSC gate row.
# Usage: i56_l3_layout.sh BUILD(builds/X) REFERENCE_RUN_DIR CAMPAIGN_DIR arm [arm ...]
set -euo pipefail
T=/opt/relion-opt-tools/testbed; S=$(realpath "$(dirname "${BASH_SOURCE[0]}")"); H=$T/src/wt/HARNESS/tests
B=$1; REF=$2; C=$3; shift 3
MASK=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults/MaskCreate/job020/mask.mrc; ANGPIX=1.244
mkdir -p "$C"
for spec in "$@"; do
    IFS=':' read -r name nt envs <<< "$spec"; D=$C/$name
    [[ -e $D ]] && { echo "$D exists" >&2; exit 2; }
    mkdir -p "$D/tmp"; cp "$T/$B/source.sha" "$D/source.sha"; echo "NTHREADS=$nt $envs" > "$D/arm_env.txt"
    (cd "$T/$B/bin" && sha256sum relion_refine_mpi) > "$D/exe.sha256"
    (
        for v in ${!RELION_@}; do unset "$v"; done
        IFS=',' read -ra kv <<< "$envs"; for x in "${kv[@]}"; do [[ -n $x ]] && export "$x"; done
        unset GPU_LOCK_ALLOW_BUSY
        cd /tmp && flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" env RELION_BIN=$T/$B/bin OUTDIR=$D/run TMPDIR=$D/tmp \
            NTHREADS=$nt RANK_WRAPPER="python3 $S/i56_rankwrap.py $D/ranks" OPENBLAS_NUM_THREADS=1 LD_LIBRARY_PATH=/opt/cuda/current/lib64 \
            bash -c 'cat /sys/fs/cgroup/cpu.stat > "$0/cpustat_before.txt"
                     nvidia-smi --query-gpu=timestamp,memory.used,clocks.sm,temperature.gpu --format=csv,noheader -lms 1000 > "$0/gpumon.csv" & smi=$!
                     rc=0; bash '"$T"'/fixtures/L3.sh || rc=$?
                     cat /sys/fs/cgroup/cpu.stat > "$0/cpustat_after.txt"; kill $smi; exit $rc' "$D"
    ) > "$D/run.log" 2>&1
    grep -q "EXIT_CODE 0" "$D/run.log"
    python3 "$H/d0_inventory.py" "$D/run" "$D/inventory" --mask "$MASK" --angpix "$ANGPIX" --run-log "$D/run.log" --jobs 10 > /dev/null
    bash "$T/tools/postproc.sh" "$D/run" > "$D/postproc.txt"
    python3 - "$REF" "$D/run" "$name" <<'E' | tee -a "$C/summary.md"
import sys, json
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.artifacts import fsc_metrics, fsc_gate
ref, run, name = sys.argv[1:]
m = fsc_metrics(run); g = fsc_gate(ref, run)
wall = [l.split()[1] for l in open(run.rsplit('/run', 1)[0] + '/run.log') if l.startswith('WALL_SECONDS')][0]
traj = json.load(open(run.rsplit('/run', 1)[0] + '/inventory/trajectory.json'))
print(f"| {name} | {len(traj) - 1} | {''.join(str(r['healpix_order']) for r in traj[1:])} | {wall} | {m['masked_0143']:.3f} | {m['masked_05']:.3f} | "
      f"{m['mean_fsc_60_120']:.4f} | {g['delta_0143']:+.4f} | {g['delta_05']:+.4f} | {g['delta_mean_fsc']:+.4f} | "
      f"{'PASS' if g['pass_010'] else 'FAIL'} | {'PASS' if g['pass_strict'] else 'FAIL'} |")
E
    rm -rf "$D/tmp"
done
