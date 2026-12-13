#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
R=$T/runs/A1
B=$T/builds/A1-fp32
export RELION_BIN=$B/bin
export PYTHONPATH=$R/pydeps${PYTHONPATH:+:$PYTHONPATH}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export NTHREADS=4
unset EXTRA_FLAGS RELION_D2C_IMPL RELION_D2C_CFG RELION_D2C_KSPLIT RELION_D2C_CHECK RELION_D2C_DBG RELION_D2C_VERBOSE RELION_A1_CHECK RELION_A1_FP32

test -x "$RELION_BIN/relion_refine"
grep -Fq 'Built target refine' "$R/build.log"
"$RELION_BIN/relion_refine" --version

run_one() {
    local regime=$1 variant=$2 rep=$3 subset=$4 check=$5
    local out=$R/$regime/$variant/$rep
    mkdir -p "$out"
    local -a mode=(-u RELION_A1_FP32)
    if [[ $variant != base ]]; then mode=(RELION_A1_FP32=1); fi
    printf '%s %s %s %s check=%s\n' "$regime" "$variant" "$rep" "$subset" "$check"
    env "${mode[@]}" OUTDIR="$out" SUBSET="$subset" RELION_A1_CHECK="$check" \
      "$T/gpu_lock.sh" bash -c '
        nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv,noheader,nounits -lms 500 >"$OUTDIR/gpu.csv" &
        pid=$!
        trap '\''kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :'\'' EXIT
        bash "$1"
      ' _ "$T/fixtures/regimes/$regime.sh" >"$out/stdout.txt" 2>"$out/stderr.txt"
    test -s "$out/run_it001_data.star"
    test -s "$out/run_it001_class001.mrc"
    if [[ $check != 0 ]]; then grep '^A1_CHECK ' "$out/stderr.txt"; fi
}

for g in G3 L5; do
    run_one "$g" diagnostic live sub200 16
done
for g in G3 L5; do
    run_one "$g" base warmup sub1000 0
    run_one "$g" a1 warmup sub1000 0
    for rep in 1 2 3; do
        if [[ $rep == 2 ]]; then
            run_one "$g" a1 "rep$rep" sub1000 0
            run_one "$g" base "rep$rep" sub1000 0
        else
            run_one "$g" base "rep$rep" sub1000 0
            run_one "$g" a1 "rep$rep" sub1000 0
        fi
    done
done
