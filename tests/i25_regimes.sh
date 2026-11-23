#!/usr/bin/env bash
# Timed pad-1 G3/L5 A/B, Q5b (read-only) vs I25. Run from the testbed root.
set -euo pipefail
tb=$PWD
out=$(realpath -m "${I25_REGIME_OUT:-$tb/runs/I25-align/regimes}")
[[ ! -e $out ]] || { echo "Refusing to overwrite $out; set I25_REGIME_OUT to a new directory" >&2; exit 2; }
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export TMPDIR=$out/tmp SUBSET=sub1000 NTHREADS=4 RELION_EXE=relion_refine
mkdir -p "$TMPDIR"
unset RELION_Q5_COARSE_WORKSPACE RELION_D2C_CFG RELION_D2C_KSPLIT RELION_D2C_CHECK \
    RELION_D2C_DBG RELION_D2C_VERBOSE RELION_ACC_SERIAL LAUNCH EXTRA_FLAGS
export RELION_D2C_IMPL=1
run() {
    local regime=$1 build=$2 rep=$3
    export OUTDIR=$out/$regime/$build/$rep RELION_BIN=$tb/builds/$build/bin
    mkdir -p "$OUTDIR"
    flock /tmp/relion-opt-build-or-bench.lock "$tb/gpu_lock.sh" bash -ec '
        nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv,noheader,nounits \
            -lms 500 >"$OUTDIR/gpu.csv" &
        logger=$!
        trap '\''kill "$logger" 2>/dev/null || :; wait "$logger" 2>/dev/null || :'\'' EXIT
        bash "$1"
    ' _ "$tb/fixtures/regimes/$regime.sh" >"$OUTDIR/stdout.txt" 2>"$OUTDIR/stderr.txt"
    test -s "$OUTDIR/run_it001_data.star"
    printf '%s %s %s\n' "$regime" "$build" "$rep"
}
for regime in G3 L5; do
    run "$regime" Q5b-coarse-workspace warmup
    run "$regime" I25-align warmup
    for rep in 1 2 3; do
        if [[ $rep == 2 ]]; then
            run "$regime" I25-align "$rep"
            run "$regime" Q5b-coarse-workspace "$rep"
        else
            run "$regime" Q5b-coarse-workspace "$rep"
            run "$regime" I25-align "$rep"
        fi
    done
done
