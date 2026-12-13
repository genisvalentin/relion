#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
R=$T/runs/Q5-translation-reuse
cd "$T"
export PATH=/opt/cuda/current/bin:$PATH
export LD_LIBRARY_PATH=/opt/cuda/current/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export RELION_BIN=$T/builds/Q5-translation-reuse/bin NTHREADS=4 SUBSET=sub1000 RELION_EXE=relion_refine
export CUDA_MPS_PIPE_DIRECTORY=$R/no-mps
unset EXTRA_FLAGS LAUNCH RELION_Q5_TRANSLATION_REUSE RELION_Q5_COARSE_WORKSPACE GPU_LOCK_ALLOW_BUSY
unset RELION_D2C_IMPL RELION_D2C_CFG RELION_D2C_KSPLIT RELION_D2C_CHECK RELION_D2C_DBG RELION_D2C_VERBOSE RELION_ACC_SERIAL RELION_A1_CHECK RELION_A1_FP32
exec 8>/tmp/relion-opt-build-or-bench.lock
flock -x 8
grep -Fxq 'BUILD_EXIT=0' "$R/build.log"
grep -q '^BUILT ' "$R/build-status.txt"
sha256sum -c "$R/build.sha256"
run_one() {
    local regime=$1 name=$2 switch=$3 subset=$4 flags=${5:-}
    local out=$R/$regime/$name
    mkdir -p "$(dirname "$out")"
    mkdir "$out"
    printf '%s %s\n' "$regime" "$name"
    OUTDIR="$out" RELION_Q5_TRANSLATION_REUSE="$switch" SUBSET="$subset" EXTRA_FLAGS="$flags" "$T/gpu_lock.sh" bash -c '
        nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv,noheader,nounits -lms 500 >"$OUTDIR/gpu.csv" &
        pid=$!
        trap '\''kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :'\'' EXIT
        bash "$1"
    ' _ "$T/fixtures/regimes/$regime.sh" >"$out/stdout.txt" 2>"$out/stderr.txt"
    grep -Fxq 'EXIT_CODE 0' "$out/stdout.txt"
    test -s "$out/run_it001_data.star"
    if [[ $flags != --skip_maximize ]]; then test -s "$out/run_it001_class001.mrc"; fi
}
case "$1" in
  check)
    for regime in G3 L5; do
        run_one "$regime" check/off check-off sub1000
        run_one "$regime" check/on check sub1000
        python "$R/check_phase.py" "$R/$regime/check/off/stderr.txt" off 1000
        python "$R/check_phase.py" "$R/$regime/check/on/stderr.txt" on 1000
    done
    for ctl in skip_rotate firstiter_cc; do
        run_one L5 "controls/$ctl-off" '' sub200 "--$ctl"
        run_one L5 "controls/$ctl-on" check sub200 "--$ctl"
        python "$R/check_phase.py" "$R/L5/controls/$ctl-on/stderr.txt" fallback 200
    done
    ;;
  timed)
    for regime in G3 L5; do
        run_one "$regime" timed/off/warmup '' sub1000
        run_one "$regime" timed/on/warmup 1 sub1000
        for r in 1 2 3; do
            if [[ $r == 2 ]]; then
                run_one "$regime" "timed/on/rep$r" 1 sub1000
                run_one "$regime" "timed/off/rep$r" '' sub1000
            else
                run_one "$regime" "timed/off/rep$r" '' sub1000
                run_one "$regime" "timed/on/rep$r" 1 sub1000
            fi
        done
    done
    ;;
  trace)
    export TMPDIR=$T/tmp SUBSET=sub200
    for regime in G3 L5; do
        for mode in off on; do
            mkdir -p "$R/$regime/trace"
            export OUTDIR=$R/$regime/trace/$mode
            mkdir "$OUTDIR"
            unset RELION_Q5_TRANSLATION_REUSE
            if [[ $mode == on ]]; then export RELION_Q5_TRANSLATION_REUSE=1; fi
            "$T/gpu_lock.sh" nsys profile --trace=cuda --sample=none --cpuctxsw=none --cuda-trace-all-apis=true \
                --output="$OUTDIR/trace" bash "$T/fixtures/regimes/$regime.sh" >"$OUTDIR/profile.log" 2>&1
            grep -Fxq 'EXIT_CODE 0' "$OUTDIR/profile.log"
            nsys export --type=sqlite --output="$OUTDIR/trace.sqlite" "$OUTDIR/trace.nsys-rep" >"$OUTDIR/export.log" 2>&1
        done
    done
    ;;
esac
sha256sum -c "$R/build.sha256"
