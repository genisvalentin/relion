#!/usr/bin/env bash
# Usage: bash tests/qualify_ctf_cache.sh {smoke|l3} ABSOLUTE_NATIVE_BUILD_REPORT_DIR
set -euo pipefail
S=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")
T=$(realpath "$S/../../..")
B=$T/builds/Q6-ctf-cache
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
BASE=$T/runs/L3/baseline_pad1
LOCK=/tmp/relion-opt-build-or-bench.lock
EXE=$B/bin/relion_refine_mpi

if [[ ${1:-} != --locked ]]; then
    [[ $# == 2 && ( $1 == smoke || $1 == l3 ) && $2 == "$T/runs/Q6-ctf-cache/qualification."* ]]
    unset GPU_LOCK_ALLOW_BUSY
    printf 'Waiting for build/benchmark lock (%s)\n' "$1"
    exec flock "$LOCK" "$T/gpu_lock.sh" bash "$0" --locked "$@"
fi
shift
[[ /proc/$$/fd/9 -ef $T/gpu.lock ]]
MODE=$1 R=$2
[[ -s $R/native.pass ]]
sha256sum -c "$R/executables.sha256"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} TMPDIR=$R
unset EXTRA_FLAGS NRANKS NTHREADS PREREAD POOL LOCAL_ORDER RANK_WRAPPER GPU_LOCK_ALLOW_BUSY
unset CUDA_VISIBLE_DEVICES CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY CUDA_MPS_ACTIVE_THREAD_PERCENTAGE
for setting in ${!RELION_@}; do unset "$setting"; done
if pgrep -af '(^|/)nvidia-cuda-mps-(server|control)( |$)'; then
    printf 'Q6 requires no CUDA MPS server\n' >&2
    exit 1
fi
set -C

if [[ $MODE == smoke ]]; then
    smoke() (
        name=$1; check=$2; shift 2
        out=$R/smoke-$name
        mkdir -p "$out/reports"
        export RELION_CTF_CACHE_DIAGNOSTICS_DIR="$out/reports"
        case $name in
            on) export RELION_CTF_CACHE=1; unset RELION_CTF_CACHE_DIAGNOSTICS_DIR;;
            off) ;;
            audit) export RELION_CTF_CACHE=1 RELION_CTF_BYTE_PARITY_DIR="$out/reports";;
            *) export RELION_CTF_CACHE=1;;
        esac
        bash "$S/tests/run_ctf_cache_smoke.sh" "$EXE" "$out" "$@"
        python3 -B "$S/tests/check_ctf_cache_smoke.py" "$check" "$out/reports" | tee "$out/check.json"
    )
    smoke off off --ctf
    smoke on off --ctf
    smoke diagnostic cache --ctf
    smoke no-ctf no_ctf
    # --pad_ctf aborts during option parsing on this branch. The host
    # scope test covers padded bypass; exercise no-CTF bypass here.
    smoke audit audit --ctf
    OPENBLAS_NUM_THREADS=1 python3 -B "$T/tools/compare_runs.py" --sym C1 \
        --json "$R/smoke-on-vs-off.json" "$R/smoke-off/run_it001_data.star" "$R/smoke-on/run_it001_data.star" \
        > "$R/smoke-on-vs-off.txt"
    sha256sum -c "$R/executables.sha256"
    printf 'MPI_SMOKE_PASS\n' | tee "$R/smoke.pass"
    exit 0
fi

[[ -s $R/smoke.pass ]]
# Verify the exact pinned fixture manifest from the audited beta-gal L3 run.
pin=$T/runs/Q6-ctf-parity/qualification.0JUlS0/provenance.txt
(cd "$P"; grep -E '^[0-9a-f]{64}  ' "$pin" | sha256sum -c -) > "$R/l3-input-pin.log"
export OPENBLAS_NUM_THREADS=1
l3() (
    name=$1 enabled=$2
    out=$R/L3-$name-$enabled
    mkdir "$out"
    printf '%s\n' "$out"
    {
        date -u +%FT%TZ
        uptime
        ps -eo pid,pcpu,comm --sort=-pcpu | sed -n '1,8p'
        nvidia-smi --query-gpu=name,driver_version,compute_cap,clocks.sm,temperature.gpu,memory.free --format=csv
        printf 'cpu.max '; python3 -c 'from pathlib import Path; print(Path("/sys/fs/cgroup/cpu.max").read_text(),end="")'
    } > "$out/conditions.txt"
    sha256sum -c "$R/executables.sha256" >> "$out/conditions.txt"
    if [[ $enabled == on ]]; then export RELION_CTF_CACHE=1; fi
    # No diagnostics, parity audit, or CTF trace in any timed job.
    nvidia-smi --query-gpu=timestamp,clocks.sm,temperature.gpu,power.draw --format=csv -lms 1000 > "$out/gpu.csv" &
    mon=$!
    trap 'kill "$mon" 2>/dev/null || :; wait "$mon" 2>/dev/null || :' EXIT
    OUTDIR="$out" RELION_BIN="$B/bin" bash "$T/fixtures/L3.sh" > "$out/refine.log" 2>&1
    kill "$mon" 2>/dev/null || :; wait "$mon" 2>/dev/null || :; trap - EXIT
    grep -Fxq 'EXIT_CODE 0' "$out/refine.log"
    for rank in 1 2; do
        grep -Fq "Thread 0 on follower $rank mapped to device 0" "$out/refine.log"
        test -s "$out/run_half${rank}_class001_unfil.mrc"
    done
    python3 -B "$T/tools/l3_summary.py" "$out/refine.log" "$out" > "$out/timers.txt"
    python3 -c 'import json, re, sys; from pathlib import Path
v = json.loads(Path(sys.argv[1]).read_text())
schedule = list(map(int, re.findall(r"^\s*Expectation iteration (\d+)", Path(v["log"]).read_text(), re.M)))
# The final expectation appears in the schedule but does not print its timer.
if v["exit"] != "0" or not v["wall"] or schedule != list(range(1,22)) or [x["iter"] for x in v["iters"]] != list(range(1,21)):
    sys.exit("L3 timing or pinned 21-iteration schedule missing")' "$out/refine_summary.json"
    bash "$T/tools/postproc.sh" "$out" > "$out/postprocess.log" 2>&1
    grep -Fq 'MaskCreate/job020/mask.mrc' "$out/pp/log.txt"
)
pair_gate() {
    local name=$1
    python3 -B "$T/tools/fsc_metrics.py" --gate "$R/L3-$name-off" "$R/L3-$name-on" | tee "$R/L3-$name-fsc.txt"
    python3 -B "$T/tools/fsc_metrics.py" --gate "$BASE" "$R/L3-$name-off" "$R/L3-$name-on" | tee "$R/L3-$name-fsc-pinned.txt"
}
grep -Fq 'MaskCreate/job020/mask.mrc' "$BASE/pp/log.txt"
# Warm both modes; only proceed to three scored pairs if this screen is promising.
l3 warm off; l3 warm on
pair_gate warm
if ! python3 - "$R" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
a, b = (json.loads((p / f'L3-warm-{mode}/refine_summary.json').read_text()) for mode in ('off', 'on'))
print(f'Warm screen: wall {a["wall"]} -> {b["wall"]} s; E-step {a["E_sum"]} -> {b["E_sum"]} s')
# Screen against a 1% improvement in wall or the targeted (summed) stage, not a qualification claim.
sys.exit(not (b['wall'] < .99*a['wall'] or b['E_sum'] < .99*a['E_sum']))
PY
then
    printf 'L3_SCREEN_NO_GAIN\n' | tee "$R/l3.status"
    exit 0
fi
l3 pair1 on; l3 pair1 off; pair_gate pair1
l3 pair2 off; l3 pair2 on; pair_gate pair2
l3 pair3 on; l3 pair3 off; pair_gate pair3
python3 - "$R" <<'PY' | tee "$R/l3-timing.txt"
import json, statistics, sys
from pathlib import Path
p = Path(sys.argv[1])
for field in ('wall', 'E_sum'):
    a, b = ([json.loads((p/f'L3-pair{i}-{mode}/refine_summary.json').read_text())[field]
             for i in (1, 2, 3)] for mode in ('off', 'on'))
    differences = [round(100*(y/x-1), 2) for x, y in zip(a, b)]
    print(f'{field}: off={a}, on={b}, paired %={differences}, median paired %={statistics.median(differences)}')
PY
sha256sum -c "$R/executables.sha256"
printf 'L3_FSC_PASS\n' | tee "$R/l3.status"
