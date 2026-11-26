#!/usr/bin/env bash
# D4 pass 3: --continue fork of a beta-gal L3 trunk checkpoint, scored like d0_fork.sh.
# Usage: fork.sh BUILD(builds/X) TRUNK_ARM_DIR CKPT_IT(3) BRANCH_DIR REF_RUN_DIR "ENV=VAL,ENV=VAL"
# The branch writes BRANCH_DIR/run/run_it*; after completion the trunk's it000..itCKPT files are symlinked in (read-only
# prefix) and the trunk log prefix is prepended, so d0_inventory.py sees the whole trajectory of this branch.
set -euo pipefail
T=/opt/relion-opt-tools/testbed; H=$T/src/wt/HARNESS/tests
B=$1; TR=$2; CK=$(printf '%03d' "$3"); D=$4; REF=$5; envs=${6:-}
# Fixture selection by env (defaults = FIX-BG-L3). HA-50K: MASK=.../EMPIAR-10097/50k/mask.mrc ANGPIX=1.31
# POSTPROC=postproc_ha50k.sh PROJ=.../datasets/EMPIAR-10097/50k CONT_FLAGS="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0"
# (the fixture scripts run without --preread_images; --continue re-parses these run-time flags, so match the trunk's).
MASK=${MASK:-/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults/MaskCreate/job020/mask.mrc}; ANGPIX=${ANGPIX:-1.244}
PROJ=${PROJ:-/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults}; POSTPROC=${POSTPROC:-postproc.sh}
CONT_FLAGS=${CONT_FLAGS:---dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0}
CKPT=$TR/run/run_it${CK}_optimiser.star; test -f "$CKPT"
if [[ ${POSTONLY:-} != 1 ]]; then
[[ -e $D ]] && { echo "$D exists" >&2; exit 2; }
# Timing is invalid on battery (laptop power cap): refuse to start unless on AC (override ALLOW_BATTERY=1, recorded).
if [[ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" != 1 && ${ALLOW_BATTERY:-0} != 1 ]]; then echo "AC power offline: refusing timed run $D" >&2; exit 3; fi
mkdir -p "$D/run" "$D/tmp"; cp "$T/$B/source.sha" "$D/source.sha"; echo "$envs" > "$D/arm_env.txt"
(cd "$T/$B" && sha256sum -c executables.sha256) > "$D/exe_check.txt"
(
    for v in ${!RELION_@}; do unset "$v"; done
    IFS=',' read -ra kv <<< "$envs"; for x in "${kv[@]}"; do [[ -n $x ]] && export "$x"; done
    unset GPU_LOCK_ALLOW_BUSY
    env | grep '^RELION_' | sort > "$D/env.txt" || true
    cd /tmp && flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" env TMPDIR=$D/tmp OPENBLAS_NUM_THREADS=1 \
        LD_LIBRARY_PATH=/opt/cuda/current/lib64 bash -c "cd $PROJ; { $T/tools/runmon.sh $D/runmon.csv \$\$ $(ls $PROJ/*.mrcs 2>/dev/null | tr '\n' ' ') & } ; t0=\$(date +%s.%N); rc=0; \
        mpirun --allow-run-as-root -n 3 $T/$B/bin/relion_refine_mpi --continue $CKPT --o $D/run/run \
          $CONT_FLAGS || rc=\$?; \
        echo WALL_SECONDS \$(python3 -c \"print(round(\$(date +%s.%N) - \$t0, 1))\"); echo EXIT_CODE \$rc"
) > "$D/run.log" 2>&1
fi
grep -q "EXIT_CODE 0" "$D/run.log"
# SCORE_LOCK=1: hold the bench lock during scoring (postprocess jobs) so they cannot overlap other agents' timed runs.
if [[ ${SCORE_LOCK:-0} == 1 ]]; then exec 8<>/tmp/relion-opt-build-or-bench.lock; flock -x 8; fi
# prefix (trunk it000..itCK, read-only symlinks; RELION --continue rewrites the restored itCK files itself, keep those)
# and combined log for the inventory
for ((i=0; i<=$3; i++)); do
    for f in "$TR"/run/run_it$(printf '%03d' "$i")_*; do
        [[ -e $f ]] || continue
        [[ -e $D/run/$(basename "$f") ]] || ln -s "$(readlink -f "$f")" "$D/run/$(basename "$f")"
    done
done
TR_LOG=$TR/run_combined.log; [[ -f $TR_LOG ]] || TR_LOG=$TR/run.log
python3 - "$TR_LOG" "$D/run.log" "$D/run_combined.log" "$(( $3 + 1 ))" <<'E'
import re, sys
tr, br, out, nxt = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
t = open(tr, errors='replace').read()
m = re.search(r'Auto-refine: Iteration= %d\b' % nxt, t)
cut = m.start() if m else len(t)
open(out, 'w').write(t[:cut] + open(br, errors='replace').read())
E
python3 "$H/d0_inventory.py" "$D/run" "$D/inventory" --mask "$MASK" --angpix "$ANGPIX" --run-log "$D/run_combined.log" --jobs 10 > /dev/null
bash "$T/tools/$POSTPROC" "$D/run" > "$D/postproc.txt"
python3 - "$REF" "$D/run" "$(basename "$D")" <<'E' | tee -a "$(dirname "$D")/summary.md"
import sys, json
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.artifacts import fsc_metrics, fsc_gate
ref, run, name = sys.argv[1:]
m = fsc_metrics(run); g = fsc_gate(ref, run)
wall = [l.split()[1] for l in open(run.rsplit('/run', 1)[0] + '/run.log') if l.startswith('WALL_SECONDS')][0]
traj = json.load(open(run.rsplit('/run', 1)[0] + '/inventory/trajectory.json'))
print(f"| {name} | {len(traj) - 1} | {''.join(str(r['healpix_order']) for r in traj[1:])} | {wall} (suffix) | {m['masked_0143']:.3f} | {m['masked_05']:.3f} | "
      f"{m['mean_fsc_60_120']:.4f} | {g['delta_0143']:+.4f} | {g['delta_05']:+.4f} | {g['delta_mean_fsc']:+.4f} | "
      f"{'PASS' if g['pass_010'] else 'FAIL'} | {'PASS' if g['pass_strict'] else 'FAIL'} |")
E
