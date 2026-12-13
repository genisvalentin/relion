#!/usr/bin/env bash
# Backlog probes: I07 existing NumPy harness, I51 current-head capture and standalone BP kernel, H8 current diagnosis.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=$T/runs/BacklogReview-20261206
B=$T/builds/H14b
SRC=$T/src/relion
NV=/opt/cuda/current/bin/nvcc
LOCK=/tmp/relion-opt-build-or-bench.lock
clean() {
  flock -w 300 "$LOCK" bash -c 'find "$1" -type f \( -name "run_it*.mrc" -o -name "*.bild" -o -path "*/pp/*.mrc" \) -print > "$1/deleted_files.txt"; bash "$2/tools/clean_run.sh" "$1"' _ "$1" "$T"
}
PIN=442e4d98002a4cae99227d09f1384d97649fd267
unset GPU_LOCK_ALLOW_BUSY
for v in ${!RELION_@}; do unset "$v"; done
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 PYTHONDONTWRITEBYTECODE=1
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}

case ${1:?select I07, I51 or H8} in
I07)
  [[ ! -e $D/I07 ]]
  J=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults/Refine3D/job019
  (cd "$J"; sha256sum run_model.star run_data.star run_it020_data.star run_it020_half{1,2}_{model.star,class001.mrc}) > "$D/i07_inputs.sha256"
  sha256sum "$D/calibrate_i07.py" "$T/phaseM/h0/"{selfcheck.py,relion.py} > "$D/i07_code.sha256"
  flock -w 300 "$LOCK" python3 "$D/calibrate_i07.py" "$D/I07"
  ;;
I51)
  [[ $(< "$B/source.sha") == "$PIN" && ! -e $D/I51 ]]
  for f in "$T/fixtures/sub1000.star" "$B/bin/relion_refine"; do [[ -s $f ]]; done
  mkdir -p "$D/I51/src-pin"
  (cd "$B"; sha256sum -c executables.sha256; cat source.sha; cat executables.sha256) > "$D/I51/receipt.txt"
  git -C "$SRC" archive "$PIN" src tests/bp8_replay.cu tests/a2_colcmp.py | tar -x -C "$D/I51/src-pin"
  printf '%s\n' 'nvcc -O3 --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp' >> "$D/I51/receipt.txt"
  flock -w 300 "$LOCK" "$NV" -O3 --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp -I "$D/I51/src-pin" "$D/I51/src-pin/tests/bp8_replay.cu" -o "$D/I51/bp8_replay" > "$D/I51/build.log" 2>&1
  sha256sum "$D/I51/bp8_replay" >> "$D/I51/receipt.txt"
  for r in L5 G3; do
    for a in base cap; do
      d=$D/I51/$r/$a; mkdir -p "$d"
      args=()
      if [[ $a == cap ]]; then args+=("RELION_BP8_DUMP=$d/bp.dump" RELION_BP8_DUMP_AT=40); fi
      flock -w 300 "$LOCK" bash "$T/gpu_lock.sh" env "${args[@]}" NTHREADS=1 RELION_BIN="$B/bin" OUTDIR="$d/run" bash "$T/fixtures/regimes/$r.sh" > "$d/run.log" 2>&1
      grep -ax 'EXIT_CODE 0' "$d/run.log"
      [[ -s $d/run/run_it001_data.star ]]
      if [[ $a == cap ]]; then [[ -s $d/bp.dump ]]; grep -ao 'BP8 dump written: [^[:space:]]*' "$d/run.log"; fi
    done
    python3 "$D/I51/src-pin/tests/a2_colcmp.py" "$D/I51/$r/base/run/run_it001_data.star" "$D/I51/$r/cap/run/run_it001_data.star" | tee "$D/I51/$r/compare.out"
    flock -w 300 "$LOCK" bash "$T/gpu_lock.sh" "$D/I51/bp8_replay" "$D/I51/$r/cap/bp.dump" > "$D/I51/$r/replay.out" 2>&1
    grep -x 'sync: no error' "$D/I51/$r/replay.out"
    grep -E '^(img|real|imag|weight|ratio)' "$D/I51/$r/replay.out"
    clean "$D/I51/$r/base"; clean "$D/I51/$r/cap"
  done
  ;;
H8)
  [[ $(< "$B/source.sha") == "$PIN" && $(< /sys/class/power_supply/AC/online) == 1 && ! -e $D/H8 ]]
  mkdir "$D/H8"
  (cd "$B"; cat source.sha; sha256sum -c executables.sha256; cat executables.sha256) > "$D/H8/receipt.txt"
  flock -w 300 "$LOCK" bash "$T/gpu_lock.sh" env NTHREADS=8 RELION_BIN="$B/bin" OUTDIR="$D/H8/run" RELION_H8_LOCKSTATS=1 RELION_H8_MEMPROBE=1 bash "$T/fixtures/L3.sh" > "$D/H8/run.log" 2>&1
  grep -ax 'EXIT_CODE 0' "$D/H8/run.log"
  for f in run_half1_class001_unfil.mrc run_half2_class001_unfil.mrc; do [[ -s $D/H8/run/$f ]]; done
  grep -aE '^H8_(LOCKSTATS|TCACHE)' "$D/H8/run.log" | tee "$D/H8/counters.txt"
  flock -w 300 "$LOCK" bash "$T/tools/postproc.sh" "$D/H8/run" > "$D/H8/postproc.log" 2>&1
  flock -w 300 "$LOCK" python3 "$T/tools/fsc_metrics.py" --gate "$T/runs/L3/baseline_pad1" "$D/H8/run" | tee "$D/H8/gates.txt"
  clean "$D/H8"
  ;;
*) exit 2;;
esac
