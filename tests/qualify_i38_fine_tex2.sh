#!/usr/bin/env bash
# Dedicated sm89 qualification. Modes: all (default), build, parity, timing.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$(cd "$(dirname "$0")/.." && pwd)
B=$T/builds/I38-fine-tex2
ROOT=$T/runs/I38-fine-tex2
CUDA=/opt/cuda/current
LOCK=/tmp/relion-opt-build-or-bench.lock
mkdir -p "$ROOT" "$T/tmp"
export LD_LIBRARY_PATH=$CUDA/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export RELION_BIN=$B/bin RELION_EXE=relion_refine NTHREADS=4
export TMPDIR=$T/tmp CUDA_MPS_PIPE_DIRECTORY=$ROOT/no-mps
export OPENBLAS_NUM_THREADS=1
unset LAUNCH EXTRA_FLAGS GPU_LOCK_ALLOW_BUSY RELION_D2C_IMPL RELION_D2C_TEX2 RELION_D2C_CHECK RELION_D2C_DBG RELION_BP_IMPL RELION_WAVG_IMPL RELION_ACC_SERIAL RELION_I38_FINE_TEX2 RELION_I38_FINE_TEX2_CHECK
mode=${1:-all}
case "$mode" in all|build|parity|timing) ;; *) exit 2;; esac
# Keep every attempt separate, including failures and lock waits.
R=$(mktemp -d "$ROOT/$mode.XXXXXX")
printf 'ARTIFACT_DIR %s\n' "$R"
if [[ $mode == all || $mode == build ]]; then
    (
        exec 8<>"$LOCK"
        flock -x 8
        cd "$S"
        "$CUDA/bin/nvcc" -D_CUDA_ENABLED -I. -std=c++17 -arch=sm_89 --default-stream per-thread \
            -Xcompiler -ffunction-sections -Xlinker --gc-sections tests/i38_fine_tex2.cu -o "$R/smoke" >"$R/smoke-build.log" 2>&1
        "$T/gpu_lock.sh" "$R/smoke" 2>&1 | tee "$R/smoke.log"
        grep -Fq 'I38 smoke PASS' "$R/smoke.log"
        cmake -S "$S" -B "$B" -DCUDA=ON -DCUDA_ARCH=89 -DCMAKE_CUDA_COMPILER="$CUDA/bin/nvcc" \
            -DCUDAToolkit_ROOT="$CUDA" -DCMAKE_BUILD_TYPE=Benchmarking -DGUI=OFF -DFETCH_WEIGHTS=OFF \
            -DCMAKE_INSTALL_PREFIX="$T/install/I38-fine-tex2" >"$R/configure.log" 2>&1
        cmake --build "$B" --target refine -j "${BUILD_JOBS:-8}" >"$R/build.log" 2>&1
        "$CUDA/bin/cuobjdump" --list-elf "$B/bin/relion_refine" >"$R/native.txt"
        grep -q 'sm_89' "$R/native.txt"
        sha256sum "$B/bin/relion_refine" >"$ROOT/binary.sha256"
        git -C "$S" rev-parse HEAD >"$ROOT/source.txt"
        echo BUILD_PASS
    )
fi
[[ $mode != build ]] || exit 0
# Run and verify precisely the same executable for both variants.
sha256sum -c "$ROOT/binary.sha256" | tee "$R/binary.txt"
[[ $(git -C "$S" rev-parse HEAD) == $(<"$ROOT/source.txt") ]]
cp "$ROOT/source.txt" "$ROOT/binary.sha256" "$R/"
"$CUDA/bin/cuobjdump" --list-elf "$B/bin/relion_refine" >"$R/native.txt"
grep -q sm_89 "$R/native.txt"

run_case() {
    local regime=$1 name=$2 variant=$3 check=$4 subset=$5 pack_available=$6
    local out=$R/$name
    mkdir "$out"
    (
        exec 8<>"$LOCK"
        flock -x 8
        export OUTDIR=$out SUBSET=$subset RELION_I38_FINE_TEX2_CHECK=$check
        if [[ $variant == 1 ]]; then export RELION_I38_FINE_TEX2=1; else unset RELION_I38_FINE_TEX2; fi
        if [[ $pack_available == 0 ]]; then export RELION_D2C_TEX2=0; fi
        sha256sum -c "$R/binary.sha256"
        "$T/gpu_lock.sh" bash -eu -c '
            nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv,noheader,nounits -lms 500 > "$OUTDIR/gpu.csv" &
            sampler=$!
            trap '\''kill "$sampler" 2>/dev/null || true; wait "$sampler" 2>/dev/null || true'\'' EXIT
            bash "$1"
        ' bash "$T/fixtures/regimes/$regime.sh"
    ) >"$out/refine.log" 2>&1
    grep -Fxq 'EXIT_CODE 0' "$out/refine.log"
    grep -Fq 'Thread 0 mapped to device 0' "$out/refine.log"
    test -s "$out/run_it001_data.star" && test -s "$out/run_it001_class001.mrc"
    sha256sum -c "$R/binary.sha256" >/dev/null
    printf '%s %s\n' "$name" "$(grep '^WALL_SECONDS ' "$out/refine.log")"
}

compare() {
    local regime=$1 ca=$2 cb=$3 name=$4 subset=$5
    local a=$R/$ca/run_it001 b=$R/$cb/run_it001
    python3 "$T/tools/compare_runs.py" "$a"_data.star "$b"_data.star \
        --mapA "$a"_class001.mrc --mapB "$b"_class001.mrc --json "$R/$name.json" >"$R/$name.log"
    python3 "$S/tests/check_i38_fine_tex2.py" compare "$R/$name.json" "$T/fixtures/thresholds_pad1.json" "$regime" "${subset#sub}" | tee -a "$R/$name.log"
}

if [[ $mode == all || $mode == parity ]]; then
    for regime in G3 L5; do
        run_case "$regime" "$regime-check-a" 0 1 sub200 1
        run_case "$regime" "$regime-check-b" 1 1 sub200 1
        python3 "$S/tests/check_i38_fine_tex2.py" scores "$R/$regime-check-a/refine.log" separate \
            | tee "$R/$regime-check-a/scores.txt"
        python3 "$S/tests/check_i38_fine_tex2.py" scores "$R/$regime-check-b/refine.log" packed \
            | tee "$R/$regime-check-b/scores.txt"
        compare "$regime" "$regime-check-a" "$regime-check-b" "$regime-parity" sub200
    done
    run_case L5 L5-fallback-a 0 0 sub200 0
    run_case L5 L5-fallback-b 1 1 sub200 0
    grep -Fq 'I38_FINE_TEX2_CHECK fallback=no_packed_texture' "$R/L5-fallback-b/refine.log"
    if grep -q 'I38_FINE_TEX2_CHECK slot=' "$R/L5-fallback-b/refine.log"; then exit 1; fi
    compare L5 L5-fallback-a L5-fallback-b L5-fallback-parity sub200
    echo PARITY_PASS
fi
if [[ $mode == all || $mode == timing ]]; then
    for regime in G3 L5; do
        run_case "$regime" "$regime-warm-a" 0 0 sub1000 1
        run_case "$regime" "$regime-warm-b" 1 0 sub1000 1
        for i in 1 2 3; do
            if [[ $i == 2 ]]; then
                run_case "$regime" "$regime-$i-b" 1 0 sub1000 1
                run_case "$regime" "$regime-$i-a" 0 0 sub1000 1
            else
                run_case "$regime" "$regime-$i-a" 0 0 sub1000 1
                run_case "$regime" "$regime-$i-b" 1 0 sub1000 1
            fi
        done
        # Postpone CPU-heavy comparisons until all timed pairs for this regime are complete.
        for i in 1 2 3; do
            compare "$regime" "$regime-$i-a" "$regime-$i-b" "$regime-$i-parity" sub1000
        done
        python3 "$S/tests/check_i38_fine_tex2.py" timing "$R" "$regime" >"$R/$regime-timing.json"
    done
    echo TIMING_PASS
fi
printf 'QUALIFICATION_EXIT=0 %s\n' "$R"
