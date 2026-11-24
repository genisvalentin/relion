#!/usr/bin/env bash
# Q6 testbed qualification. Usage: tests/qualify_live_ctf_trace.sh TESTBED BUILD_DIR RUN_DIR
# BUILD_DIR must already contain the native CUDA build. RUN_DIR must be dedicated to Q6.
set -euo pipefail
T=$(realpath "$1"); B=$(realpath "$2"); R=$(realpath "$3")
S=$(realpath "$(dirname "$0")/..")
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
LOCK=/tmp/relion-opt-build-or-bench.lock
CUDA=/opt/cuda/current
EXE=$B/bin/relion_refine_mpi
BASE=$T/runs/L3/baseline_pad1
mkdir -p "$R"
export LD_LIBRARY_PATH=$CUDA/lib64:${LD_LIBRARY_PATH:-}
python3 -B "$S/tests/test_live_ctf_trace.py" -v > "$R/host-tests.log" 2>&1

# Hold build/time exclusion first, then take the GPU lock inside it.
if [[ ${Q6_INSIDE_LOCKS:-} != 1 ]]; then
    export Q6_INSIDE_LOCKS=1
    exec flock "$LOCK" "$T/gpu_lock.sh" bash "$0" "$T" "$B" "$R"
fi

unset EXTRA_FLAGS NRANKS NTHREADS PREREAD POOL LOCAL_ORDER RANK_WRAPPER
unset CUDA_VISIBLE_DEVICES CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY CUDA_MPS_ACTIVE_THREAD_PERCENTAGE
unset RELION_CTF_TRACE_DIR RELION_CTF_TRACE_MAX_RECORDS RELION_STAGE_TIMERS RELION_MSTEP_THREADS
unset RELION_D2C_IMPL RELION_D2C_CFG RELION_D2C_KSPLIT RELION_D2C_CHECK RELION_D2C_DBG RELION_D2C_VERBOSE RELION_ACC_SERIAL
if pgrep -af '(^|/)nvidia-cuda-mps-(server|control)( |$)'; then
    printf '%s\n' 'Q6 requires no CUDA MPS server' >&2; exit 1
fi

for case in smoke-on smoke-no-ctf smoke-off L3; do
    mkdir "$R/$case"
    mkdir "$R/$case/trace"
done

{
    git -C "$S" rev-parse HEAD
    git -C "$S" status --porcelain
    "$EXE" --version
    nvidia-smi --query-gpu=name,driver_version,compute_cap,memory.total,memory.free --format=csv
    awk '{print FILENAME,$0}' /sys/fs/cgroup/{cpu.max,memory.max,memory.current}
    df -h "$R" "$B"
    sha256sum "$EXE" "$T/fixtures/L3.sh" "$T/tools/postproc.sh" "$T/tools/fsc_metrics.py" \
        "$T/fixtures/sub200.star" "$BASE/pp/postprocess.star" \
        "$P/Extract/job018/particles.star" "$P/Class3D/job016/run_it025_class001_box256.mrc" \
        "$P/MaskCreate/job020/mask.mrc" "$P/mtf_k2_200kV.star" \
        /opt/relion-opt-tools/relion-fixed/bin/relion_postprocess
    # Image names are relative to the fixture directory. Keep a stack-level manifest.
    cd "$P"
    awk '$6 ~ /@.*[.]mrcs$/ {sub(/^.*@/,"",$6); print $6}' Extract/job018/particles.star |
        sort -u | xargs -r sha256sum
    printf '%s\n' 'L3 layout: n3 j4 GPU 0 no MPS, fixtures/L3.sh defaults; job020 mask, postproc.sh defaults'
} > "$R/provenance.txt" 2>&1
sha256sum "$EXE" > "$R/executable.sha256"
"$CUDA/bin/cuobjdump" --list-elf "$EXE" > "$R/cubins.txt"
grep -q 'sm_89' "$R/cubins.txt"
strings "$EXE" > "$R/binary-strings.tmp"
grep -Fxq 'RELION_CTF_TRACE_DIR' "$R/binary-strings.tmp"
rm "$R/binary-strings.tmp"

gpu_used() {
    grep -Fq 'Thread 0 on follower 1 mapped to device 0' "$1"
    grep -Fq 'Thread 0 on follower 2 mapped to device 0' "$1"
}

smoke() (
    cd "$P"
    case=$1; shift
    out=$R/$case
    if [[ $case != smoke-off ]]; then export RELION_CTF_TRACE_DIR="$out/trace"; fi
    mpirun --allow-run-as-root -n 3 "$EXE" --i "$T/fixtures/sub200.star" \
        --ref Refine3D/job019/run_class001.mrc --o "$out/run" --K 1 --iter 1 \
        --tau2_fudge 1 --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
        --oversampling 1 --offset_range 5 --offset_step 2 --sym C1 --healpix_order 3 --ini_high 12 \
        --gpu 0 --j 4 --pool 10 --preread_images --dont_combine_weights_via_disc --random_seed 1 --pad 1 \
        "$@" > "$out/refine.log" 2>&1
    gpu_used "$out/refine.log"
    test -s "$out/run_it001_data.star"
    test -s "$out/run_it001_class001.mrc"
)

smoke smoke-on --ctf
python3 -B "$S/tests/summarize_live_ctf_trace.py" "$R/smoke-on/trace" --ranks 1 2 --particles 200 > "$R/smoke-on/summary.json"
smoke smoke-no-ctf
smoke smoke-off --ctf
for case in smoke-no-ctf smoke-off; do
    test -z "$(find "$R/$case/trace" -mindepth 1 -maxdepth 1 -print -quit)"
done
printf '%s\n' 'SMOKE_PASS: ranks 1+2 / no CTF / opt-out'

nvidia-smi --query-gpu=timestamp,memory.used,memory.free,temperature.gpu,clocks.sm,power.draw --format=csv -l 2 > "$R/L3/gpu.csv" &
gpu_monitor=$!
trap 'kill "$gpu_monitor" 2>/dev/null || true; wait "$gpu_monitor" 2>/dev/null || true' EXIT
OUTDIR="$R/L3" RELION_BIN="$B/bin" RELION_CTF_TRACE_DIR="$R/L3/trace" bash "$T/fixtures/L3.sh" > "$R/L3/refine.log" 2>&1
grep -Fxq 'EXIT_CODE 0' "$R/L3/refine.log"
gpu_used "$R/L3/refine.log"
for half in 1 2; do test -s "$R/L3/run_half${half}_class001_unfil.mrc"; done
sha256sum -c "$R/executable.sha256"
python3 -B "$S/tests/summarize_live_ctf_trace.py" "$R/L3/trace" --ranks 1 2 --particles 4501 > "$R/L3/summary.json"
python3 -c 'import json,re,sys; from pathlib import Path
p=Path(sys.argv[1]); log=(p/"refine.log").read_text(); j=json.loads((p/"summary.json").read_text());
expected=[int(x) for x in re.findall(r"^\s*Expectation iteration (\d+)", log, re.M)];
assert expected and all([r["iteration"] for r in rank["iterations"]] == expected for rank in j["ranks"]), expected' "$R/L3"
printf '%s\n' 'L3_TRACE_PASS: both followers covered every expectation iteration'

bash "$T/tools/postproc.sh" "$R/L3" > "$R/L3/postprocess.log" 2>&1
grep -Fq 'MaskCreate/job020/mask.mrc' "$BASE/pp/log.txt"
grep -Fq 'MaskCreate/job020/mask.mrc' "$R/L3/pp/log.txt"
python3 "$T/tools/fsc_metrics.py" --gate "$BASE" "$R/L3" | tee "$R/L3/fsc-gate.txt"
