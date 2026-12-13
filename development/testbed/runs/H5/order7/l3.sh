#!/usr/bin/env bash
# FIX-BG-L3 matched same-binary order-7 on/off; no timing from debug runs.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
B=$T/builds/H5Order7
D=$(realpath -m "${1:?fresh results directory}")
sha=${2:?source commit}
R=$T/runs/L3/baseline_pad1
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
[[ $(<"$B/source.sha") == "$sha" ]]
mkdir "$D"
(cd "$B"; sha256sum -c executables.sha256) | tee "$D/build.txt"
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
power() {
    [[ $(</sys/class/power_supply/AC/online) == 1 ]]
    for q in /sys/devices/system/cpu/cpufreq/policy*/energy_performance_preference; do [[ $(<"$q") == performance ]] || return 1; done
}
cd "$P"
for f in Extract/job018/particles.star Class3D/job016/run_it025_class001_box256.mrc MaskCreate/job020/mask.mrc "$R/pp/postprocess.star"; do test -s "$f"; done
sha256sum Extract/job018/particles.star Class3D/job016/run_it025_class001_box256.mrc MaskCreate/job020/mask.mrc "$R/pp/postprocess.star" "$T/fixtures/L3.sh" "$T/tools/postproc.sh" > "$D/input.sha256"
cp /sys/fs/cgroup/cpu.max "$D/cpu.max"
arm() {
    local name=$1 mode=$2 threads=$3 out="$D/$1" app mon rc=0
    local opts=()
    case $mode in
        off) opts=(RELION_H5_ORDER7=0);;
        check) opts=(RELION_BB1_CHECK=1);;
    esac
    power
    mkdir "$out"
    printf '%s\n' "NTHREADS=$threads" "${opts[@]}" > "$out/env.txt"
    "$T/gpu_lock.sh" env "${opts[@]}" RELION_BIN="$B/bin" NTHREADS="$threads" OUTDIR="$out/run" \
        timeout 600 bash "$T/fixtures/L3.sh" > "$out/run.log" 2>&1 &
    app=$!
    bash "$T/tools/runmon.sh" "$out/runmon.csv" "$app" > "$out/monitor.log" 2>&1 &
    mon=$!
    wait "$app" || rc=$?
    kill "$mon" 2>/dev/null || :
    wait "$mon" 2>/dev/null || :
    [[ $rc == 0 ]]
    power
    grep -qx 'EXIT_CODE 0' "$out/run.log"
    for h in 1 2; do test -s "$out/run/run_half${h}_class001_unfil.mrc"; done
    test -s "$out/run/run_optimiser.star"
    if [[ $mode == check ]]; then
        grep -a -o 'H5_TREE_CHECK coarse_order=7 blocks=[0-9]*' "$out/run.log" | sort | uniq -c > "$out/engagement.txt"
        ! grep -a -q 'BB1_CHECK: culled direction selection differs' "$out/run.log"
    fi
    echo "$name $(grep -ax 'WALL_SECONDS .*' "$out/run.log")"
}
arm warmup off 8
arm off-1 off 8; arm on-1 on 8
arm on-2 on 8; arm off-2 off 8
arm off-3 off 8; arm on-3 on 8
# Layout screen: compare H5 on/off at each higher thread count, not with j8 alone.
arm on-j12 on 12; arm off-j12 off 12
arm off-j16 off 16; arm on-j16 on 16
arm check check 8
for name in warmup off-1 on-1 on-2 off-2 off-3 on-3 on-j12 off-j12 off-j16 on-j16 check; do
    bash "$T/tools/postproc.sh" "$D/$name/run"
done
status=0
for suffix in 1 2 3 j12 j16; do
    python3 "$T/tools/fsc_metrics.py" --gate "$D/off-$suffix/run" "$D/on-$suffix/run" | tee "$D/gate-pair-$suffix.txt" || status=1
done
paths=(); for p in "$D"/*/run; do paths+=("$p"); done
python3 "$T/tools/fsc_metrics.py" --gate "$R" "${paths[@]}" | tee "$D/gate-pinned.txt" || status=1
sha256sum -c "$D/input.sha256"
(cd "$B"; sha256sum -c executables.sha256)
python3 - "$D" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); out=[]
for leaf in sorted(p.glob('*/run')):
    for x in sorted([*leaf.glob('run_it*.mrc'), *(leaf/'pp').glob('*.mrc'), *leaf.glob('*.bild')]):
        if x.is_file() and not x.is_symlink(): out.append((str(x.relative_to(p)), x.stat().st_size))
(p/'deleted.tsv').write_text(''.join(f'{x}\t{s}\n' for x,s in out))
PY
bash "$T/tools/clean_run.sh" "${paths[@]}" > "$D/cleanup.log"
exit "$status"
