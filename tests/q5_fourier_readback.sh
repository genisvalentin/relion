#!/usr/bin/env bash
# Testbed qualification for this worktree; run after I42 releases the machine.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$(cd "$(dirname "$0")/.." && pwd)
B=$T/builds/Q5-fourier-readback
R=$T/runs/Q5-fourier-readback
CUDA=/opt/cuda/current
LOCK=/tmp/relion-opt-build-or-bench.lock
PHASE=${1:-}
case "$PHASE" in host|build|smoke|reconstruct|timing|profile|l3) ;; *) echo "usage: $0 {host|build|smoke|reconstruct|timing|profile|l3 {pageable|pinned}}" >&2; exit 2;; esac
cd "$T"
mkdir -p "$B" "$R"
D=$(mktemp -d "$R/$PHASE.XXXXXX")
echo "$D"
for k in ${!RELION_@}; do unset "$k"; done
unset SUBSET NTHREADS EXTRA_FLAGS LAUNCH NRANKS POOL PREREAD LOCAL_ORDER RANK_WRAPPER GPU_LOCK_ALLOW_BUSY CUDA_VISIBLE_DEVICES
export LD_LIBRARY_PATH="$CUDA/lib64:${LD_LIBRARY_PATH:-}" OPENBLAS_NUM_THREADS=1 PYTHONPATH="$T/runs/A1/pydeps"
export CUDA_MPS_PIPE_DIRECTORY="$R/no-mps"
locked() {
  if [[ ${Q5_WAIT_FOR_LOCK:-0} == 1 ]]; then flock "$LOCK" "$@"
  else flock -n -E 75 "$LOCK" "$@"
  fi
}
gpu() { locked "$T/gpu_lock.sh" "$@"; }
trap 'rc=$?; if [[ $rc == 75 ]]; then echo "Shared build/GPU busy; retry after I42 and other work finish." >&2; fi; exit "$rc"' EXIT
{
  git -C "$S" rev-parse HEAD
  git -C "$S" status --short
  cmake --version
  "$CUDA/bin/nvcc" --version
  "$CUDA/bin/nvcc" --list-gpu-code
} > "$D/provenance.txt"

case "$PHASE" in
host)
  c++ -std=c++11 -O2 -DNDEBUG -Wall -Wextra -Werror -I"$S" "$S/tests/fourier_readback_host.cpp" -o "$B/fourier-host"
  "$B/fourier-host"
  c++ -std=c++11 -g -fsanitize=address,undefined -fno-omit-frame-pointer -I"$S" "$S/tests/fourier_readback_host.cpp" -o "$B/fourier-host-sanitize"
  "$B/fourier-host-sanitize"
  echo HOST_RELEASE_ASAN_UBSAN_PASS | tee "$D/result.txt"
  exit
  ;;
build|profile)
  kind=Release
  if [[ $PHASE == profile ]]; then B=$B/profile; kind=Profiling; fi
  targets=(refine)
  if [[ $PHASE == build ]]; then targets+=(refine_mpi fourier_readback_host_test fourier_readback_cuda_test); fi
  locked bash -euc 's=$1 b=$2 kind=$3 cuda=$4; shift 4
    cmake -S "$s" -B "$b" -DCUDA=ON -DCUDA_ARCH=89 -DCMAKE_CUDA_ARCHITECTURES=89 \
      -DCMAKE_CUDA_COMPILER="$cuda/bin/nvcc" -DCUDAToolkit_ROOT="$cuda" \
      -DCMAKE_BUILD_TYPE="$kind" -DGUI=OFF -DFETCH_WEIGHTS=OFF -DBUILD_TESTS=ON
    cmake --build "$b" --parallel "${Q5_BUILD_JOBS:-6}" --target "$@"
  ' _ "$S" "$B" "$kind" "$CUDA" "${targets[@]}" > "$D/build.log" 2>&1
  for target in "${targets[@]}"; do
    [[ $target == refine* ]] || continue
    e=$B/bin/relion_$target
    "$CUDA/bin/cuobjdump" --list-elf "$e" > "$D/$target.cubins.txt"
    grep -q sm_89 "$D/$target.cubins.txt"
    "$e" --version > "$D/$target.version.txt"
    grep -Fq 'CUDA-ACC=single' "$D/$target.version.txt"
    sha256sum "$e" >> "$D/binaries.sha256"
  done
  if [[ $PHASE == build ]]; then
    ctest --test-dir "$B" -R '^fourier_readback_(host|config)$' --output-on-failure | tee "$D/ctest.log"
    grep -Fq '100% tests passed, 0 tests failed out of 2' "$D/ctest.log"
    sha256sum "$S/src/acc/utilities_impl.h" "$S/src/acc/acc_ml_optimiser_impl.h"         "$S/src/acc/cuda/cuda_ml_optimiser.cu" "$S/src/acc/cuda/fourier_readback"*.h         "$S/tests/fourier_readback_"*.cpp > "$D/sources.sha256"
    cp "$D/sources.sha256" "$D/binaries.sha256" "$B/"
    echo NATIVE_BUILD_AND_HOST_CTEST_PASS
    exit
  fi
  ;;
esac

bin=$B/bin
[[ -x $bin/relion_refine ]]
if [[ $PHASE != profile ]]; then
  sha256sum -c "$B/sources.sha256" "$B/binaries.sha256" > "$D/build-receipt.txt"
fi
sha256sum "$bin/relion_refine" > "$D/exercised.sha256"
# Exit and CUDA dispatch are checked independently of launcher return status.
regime() {
  local regime=$1 mode=$2 out=$3 subset=$4 cap=$5 verify=$6
  mkdir "$out"
  gpu env RELION_BIN="$bin" OUTDIR="$out" SUBSET="$subset" NTHREADS=4 \
      RELION_Q5_FOURIER_READBACK="$mode" RELION_Q5_FOURIER_READBACK_CAP_BYTES="$cap" \
      RELION_Q5_FOURIER_READBACK_VERIFY="$verify" bash "$T/fixtures/regimes/$regime.sh" > "$out/refine.log" 2>&1
  grep -Fxq 'EXIT_CODE 0' "$out/refine.log"
  grep -Eq 'GPU-accelerated|mapped to device' "$out/refine.log"
  test -s "$out/run_it001_data.star"
}
require_readbacks() {
  local log=$1 mode=$2 path=$3
  for site in unmasked masked; do
    grep -Eq "^Q5_FOURIER_READBACK mode=$mode site=$site path=$path bytes=[1-9][0-9]*$" "$log"
  done
  if [[ $path == fallback ]]; then ! grep -q ' path=parity ' "$log";
  else ! grep -q ' path=fallback ' "$log"; fi
}

case "$PHASE" in
smoke)
  test_exe=$B/bin/fourier_readback_cuda_test
  [[ -x $test_exe ]] || test_exe=$B/tests/fourier_readback_cuda_test
  [[ -x $test_exe ]]
  gpu "$test_exe" > "$D/cuda-unit.log" 2>&1
  grep -Fq 'CUDA pageable/pinned gate, byte parity, reuse and cap passed' "$D/cuda-unit.log"
  gpu "$CUDA/bin/compute-sanitizer" --tool memcheck --error-exitcode 42 "$test_exe" > "$D/cuda-unit-memcheck.log" 2>&1
  grep -Fq 'ERROR SUMMARY: 0 errors' "$D/cuda-unit-memcheck.log"
  for r in G3 L5; do
    regime "$r" transient "$D/$r-transient" sub200 2097152 0
    ! grep -q Q5_FOURIER_READBACK "$D/$r-transient/refine.log"
    for mode in pageable pinned; do
      regime "$r" "$mode" "$D/$r-$mode" sub200 2097152 1
      require_readbacks "$D/$r-$mode/refine.log" "$mode" parity
    done
  done
  regime L5 pinned "$D/L5-cap-fallback" sub200 1 1
  require_readbacks "$D/L5-cap-fallback/refine.log" pinned fallback
  echo CUDA_SMOKE_AND_PRODUCTION_BYTE_PARITY_PASS
  ;;
reconstruct)
  # Same particle images with rlnReconstructImageName populated solely to
  # activate the third production call on convergence; not an L3 score run.
  p=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
  src=$p/Extract/job018/particles.star
  input=$D/reconstruct.star
  python3 "$S/tests/q5_fourier_readback_summary.py" add-reconstruct "$src" "$input" | tee "$D/input.json"
  sha256sum "$src" "$input" "$bin/relion_refine_mpi" >> "$D/exercised.sha256"
  wrapper=$D/rank-wrapper
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'a=("$@"); count=0' \
      'for i in "${!a[@]}"; do if [[ ${a[i]} == --i ]]; then a[i+1]=$Q5_TEST_RECONSTRUCT_STAR; count=$((count+1)); fi; done' \
      '[[ $count == 1 ]]; exec "${a[@]}"' > "$wrapper"
  chmod +x "$wrapper"
  for mode in pageable pinned; do
    out=$D/$mode; mkdir "$out"
    gpu env RELION_BIN="$bin" OUTDIR="$out" RANK_WRAPPER="$wrapper" Q5_TEST_RECONSTRUCT_STAR="$input" \
      RELION_Q5_FOURIER_READBACK="$mode" RELION_Q5_FOURIER_READBACK_VERIFY=1 \
      bash "$T/fixtures/L3.sh" > "$out/refine.log" 2>&1
    grep -Fxq 'EXIT_CODE 0' "$out/refine.log"
    grep -Fq 'Using rlnReconstructImageName' "$out/refine.log"
    require_readbacks "$out/refine.log" "$mode" parity
    grep -Eq "^Q5_FOURIER_READBACK mode=$mode site=reconstruct path=parity bytes=[1-9][0-9]*$" "$out/refine.log"
  done
  echo RECONSTRUCT_PRODUCTION_BYTE_PARITY_PASS
  ;;
timing)
  # Rotating/reversing order across blocks; no parity check or profiler in wall runs.
  orders=('transient pageable pinned' 'pinned pageable transient' 'pageable pinned transient'
          'transient pinned pageable' 'pinned transient pageable' 'pageable transient pinned')
  for r in G3 L5; do
    for mode in transient pageable pinned; do regime "$r" "$mode" "$D/$r-warm-$mode" sub1000 2097152 0; done
    for i in "${!orders[@]}"; do
      for mode in ${orders[i]}; do regime "$r" "$mode" "$D/$r-$i-$mode" sub1000 2097152 0; done
    done
  done
  python3 "$S/tests/q5_fourier_readback_summary.py" timing "$D" | tee "$D/wall.json"
  ;;
profile)
  # Separate build and runs. Do not use profiler wall time for end-to-end credit.
  for r in G3 L5; do
    for mode in transient pageable pinned; do
      out=$D/$r-$mode; mkdir "$out"
      gpu "$CUDA/bin/nsys" profile --trace=cuda,nvtx --sample=none --cpuctxsw=none --force-overwrite=true -o "$out/trace" \
        env RELION_BIN="$bin" OUTDIR="$out" SUBSET=sub1000 NTHREADS=4 RELION_Q5_FOURIER_READBACK="$mode" \
        bash "$T/fixtures/regimes/$r.sh" > "$out/refine.log" 2>&1
      grep -Fxq 'EXIT_CODE 0' "$out/refine.log"
      test -s "$out/run_it001_data.star"
      locked "$CUDA/bin/nsys" export --type sqlite --output "$out/trace.sqlite" "$out/trace.nsys-rep" > "$out/export.log" 2>&1
    done
  done
  python3 "$S/tests/q5_fourier_readback_summary.py" profile "$D" | tee "$D/copy-wait.json"
  ;;
l3)
  candidate=${2:-}
  [[ $candidate == pageable || $candidate == pinned ]]
  sha256sum "$bin/relion_refine_mpi" >> "$D/exercised.sha256"
  for mode in transient "$candidate"; do
    out=$D/$mode; mkdir "$out"
    gpu env RELION_BIN="$bin" OUTDIR="$out" RELION_Q5_FOURIER_READBACK="$mode" \
      bash "$T/fixtures/L3.sh" > "$out/refine.log" 2>&1
    grep -Fxq 'EXIT_CODE 0' "$out/refine.log"
    for h in 1 2; do
      grep -Fq "Thread 0 on follower $h mapped to device 0" "$out/refine.log"
      test -s "$out/run_half${h}_class001_unfil.mrc"
    done
    locked bash "$T/tools/postproc.sh" "$out" > "$out/postproc.log" 2>&1
  done
  python3 tools/fsc_metrics.py --gate "$D/transient" "$D/$candidate" | tee "$D/fsc-paired.txt"
  python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 "$D/transient" "$D/$candidate" | tee "$D/fsc-pinned.txt"
  echo L3_FSC_GATE_PASS
  ;;
esac
sha256sum -c "$D/exercised.sha256"
