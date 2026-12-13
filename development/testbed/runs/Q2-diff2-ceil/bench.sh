#!/usr/bin/env bash
set -euo pipefail
cd /opt/relion-opt-tools/testbed
root=$PWD/runs/Q2-diff2-ceil
mkdir "$root/l2"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} TMPDIR=$PWD/tmp
export NTHREADS=4
unset RELION_D2C_IMPL RELION_D2C_CHECK RELION_D2C_TEX2 EXTRA_FLAGS LAUNCH RELION_EXE SUBSET
exec 8>/tmp/relion-opt-build-or-bench.lock; flock 8
grep -qx BUILD_EXIT=0 "$root/build.log"
sha256sum -c "$root/binary-sha256.txt"
run_one() {
  local regime=$1 build=$2 label=$3 out="$root/l2/$1/$2/$3"
  mkdir -p "$out"
  export RELION_BIN="$PWD/builds/$build/bin" OUTDIR="$out"
  if [[ "$label" == trace ]]; then
    ./gpu_lock.sh env RELION_D2C_VERBOSE=1 bash "$root/trace_run.sh" "$root/trace_diff2.so" "$out/launches.tsv" "$PWD/fixtures/regimes/$regime.sh" >"$out/run.log" 2>"$out/run.err"
    test -s "$out/launches.tsv"
  else
    ./gpu_lock.sh bash -c '
      nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv,noheader,nounits -lms 500 > "$OUTDIR/gpu.csv" &
      sample=$!; trap "kill $sample 2>/dev/null || true; wait $sample 2>/dev/null || true" EXIT
      bash "$1"
    ' _ "$PWD/fixtures/regimes/$regime.sh" >"$out/run.log" 2>"$out/run.err"
  fi
  grep -qx 'EXIT_CODE 0' "$out/run.log"
  test -s "$out/run_it001_data.star"; test -s "$out/run_it001_class001.mrc"
  printf '%s\t%s\t%s\t' "$regime" "$build" "$label"; grep -E '^expectation\s*:' "$out/run.log" | tail -1
}
for r in G3 L5; do
  for b in INT2-bench Q2-diff2-ceil; do run_one "$r" "$b" warmup; done
  for i in 1 2 3; do
    if [[ "$i" == 2 ]]; then order=(Q2-diff2-ceil INT2-bench); else order=(INT2-bench Q2-diff2-ceil); fi
    for b in "${order[@]}"; do run_one "$r" "$b" "rep$i"; done
  done
  for b in INT2-bench Q2-diff2-ceil; do run_one "$r" "$b" trace; done
done
