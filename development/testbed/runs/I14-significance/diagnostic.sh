#!/usr/bin/env bash
set -euo pipefail
cd /opt/relion-opt-tools/testbed
T=$PWD; S=$T/src/wt/I14-significance; R=$T/runs/I14-significance; B=$T/builds/I14-significance
P=$S/src/acc/acc_ml_optimiser_impl.h
phase=${1:?red or green}
[[ $phase == red || $phase == green ]]
mkdir "$R/$phase"
export TMPDIR=$R/$phase LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export RELION_BIN=$B/diag/bin NTHREADS=4 SUBSET=sub200 RELION_EXE=relion_refine
unset EXTRA_FLAGS LAUNCH RELION_D2C_IMPL RELION_D2C_CFG RELION_D2C_KSPLIT RELION_D2C_CHECK RELION_D2C_DBG RELION_D2C_VERBOSE RELION_ACC_SERIAL RELION_A1_CHECK RELION_A1_FP32 RELION_Q5_COARSE_WORKSPACE
(
  flock 9
  cp "$P" "$R/$phase/original.h"
  trap 'cp "$R/$phase/original.h" "$P"' EXIT
  python3 "$R/diagnostic.py" inject "$P"
  cp "$P" "$R/$phase/instrumented.h"
  cmake -S "$S" -B "$B/diag" -DCUDA=ON -DCUDA_ARCH=89 -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc -DCUDAToolkit_ROOT=/opt/cuda/current -DCMAKE_BUILD_TYPE=Benchmarking -DGUI=OFF -DFETCH_WEIGHTS=OFF > "$R/$phase/configure.log" 2>&1
  cmake --build "$B/diag" --parallel 6 --target refine > "$R/$phase/build.log" 2>&1
) 9>/tmp/relion-opt-build-or-bench.lock
/opt/cuda/current/bin/cuobjdump --list-elf "$RELION_BIN/relion_refine" > "$R/$phase/cubins.txt"
grep -q sm_89 "$R/$phase/cubins.txt"
sha256sum "$RELION_BIN/relion_refine" > "$R/$phase/binary.sha256"
rc=0
for case in normal single cc no-over; do
  export OUTDIR=$R/$phase/$case
  mkdir "$OUTDIR"
  case "$case" in
    normal) EXTRA_FLAGS= ;;
    single) EXTRA_FLAGS='--sigma_ang 0.0001 --offset_range 0' ;;
    cc) EXTRA_FLAGS=--firstiter_cc ;;
    no-over) EXTRA_FLAGS='--oversampling 0' ;;
  esac
  export EXTRA_FLAGS
  if flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$T/fixtures/regimes/G3.sh" > "$OUTDIR/run.log" 2> "$OUTDIR/run.err"; then
    grep -Fxq 'EXIT_CODE 0' "$OUTDIR/run.log"
    test -s "$OUTDIR/run_it001_data.star"
    test -s "$OUTDIR/run_it001_class001.mrc"
  else
    printf 'Run failed: %s\n' "$case"; rc=2; continue
  fi
  verdict=0
  python3 "$R/diagnostic.py" verify "$OUTDIR/run.err" "$case" || verdict=$?
  want=0
  if [[ $phase == red && $case != cc ]]; then want=1; fi
  if [[ $verdict != "$want" ]]; then
    printf 'Unexpected verdict: %s observed=%s expected=%s\n' "$case" "$verdict" "$want"
    rc=2
  elif [[ $rc == 0 && $want == 1 ]]; then
    rc=1
  fi
done
exit "$rc"
