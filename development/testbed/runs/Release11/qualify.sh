#!/usr/bin/env bash
# Release v11: no RELION feature flags in measured arms. JIT is diagnostic, never native Pascal evidence.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
O=${1:?fresh evidence directory}
exec 9>/tmp/relion-opt-build-or-bench.lock
flock 9
[[ ! -e $O ]]
mkdir -p "$O"
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET
export OPENBLAS_NUM_THREADS=1
P=$T/builds/V11-Pascal
M=$T/builds/V11-Mixed
A=$T/builds/V11-Ada
V=$T/builds/H7FineDefault
TK12=$T/toolchains/cuda-12.9.1-glibc241
[[ $(<"$A/source.sha") == $(<"$P/source.sha") && $(<"$A/source.sha") == $(<"$M/source.sha") ]]
[[ $(<"$V/source.sha") == bca0d4902e7a69d68285e1650ff2ddab2f587e12 ]]
for d in "$A" "$P" "$M" "$V"; do (cd "$d" && sha256sum -c executables.sha256); done
power() {
  [[ $(</sys/class/power_supply/AC/online) == 1 ]]
  [[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
}
power
python3 "$T/runs/C1/check-bb7-codegen.py" "$TK12/bin/cuobjdump" "$M" 60 89 > "$O/mixed-bb7-sass.txt"
for arm in ada pascal-jit mixed; do
  case "$arm" in
    ada) bin=$A/install/bin; tk=/opt/cuda/current ;;
    pascal-jit) bin=$P/install/bin; tk=$TK12 ;;
    mixed) bin=$M/bin; tk=$TK12 ;;
  esac
  for regime in G3 L5; do
    power
    p=$O/$arm/$regime
    mkdir -p "$p"
    runtime=()
    # sm_60 cubins cannot load on Ada, so the Pascal executable must JIT
    # its own PTX. Leave CUDA libraries free to load their native images.
    if [[ $arm == mixed ]]; then runtime=(CUDA_DISABLE_PTX_JIT=1); fi
    "$T/gpu_lock.sh" env "${runtime[@]}" LD_LIBRARY_PATH="$tk/lib64" RELION_BIN="$bin" OUTDIR="$p/run" \
      bash "$T/fixtures/regimes/$regime.sh" > "$p/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$p/run.log"
    test -s "$p/run/run_it001_class001.mrc"
    if [[ $arm == pascal-jit ]]; then
      if grep -Eq '^A2_STATS |^A0_TF32 ' "$p/run.log"; then exit 1; fi
    elif [[ $regime == G3 ]]; then
      grep -E '^A2_STATS B=8 .*gemm_calls=[1-9][0-9]* ' "$p/run.log"
      grep -E '^A0_TF32 gemms=[1-9][0-9]* ' "$p/run.log"
    fi
    echo "V11_L2_SMOKE_PASS $arm $regime"
  done
done
# One warm-up followed by reversed pairs. L3 final-map gates use the frozen mask.
export LD_LIBRARY_PATH=/opt/cuda/current/lib64 NTHREADS=8
for arm in warm base1 cand1 cand2 base2 base3 cand3; do
  power
  p=$O/$arm
  bin=$A/install/bin
  if [[ $arm == base* ]]; then bin=$V/bin; fi
  mkdir -p "$p"
  "$T/gpu_lock.sh" env RELION_BIN="$bin" OUTDIR="$p/run" bash "$T/fixtures/L3.sh" > "$p/run.log" 2>&1 &
  pid=$!
  bash "$T/tools/runmon.sh" "$p/runmon.csv" "$pid" > "$p/monitor.log" 2>&1 &
  monitor=$!
  wait "$pid"
  wait "$monitor" || true
  grep -qx 'EXIT_CODE 0' "$p/run.log"
  [[ $(find "$p/run" -name '*_half1_model.star' -printf '.' | wc -c) == 21 ]]
  grep '^WALL_SECONDS ' "$p/run.log" | sed "s/^/$arm /"
  if [[ $arm == warm ]]; then continue; fi
  bash "$T/tools/postproc.sh" "$p/run"
done
{
  for n in 1 2 3; do
    python3 "$T/tools/fsc_metrics.py" --gate "$O/base$n/run" "$O/cand$n/run"
  done
  python3 "$T/tools/fsc_metrics.py" --gate "$T/runs/L3/baseline_pad1" "$O/cand1/run" "$O/cand2/run" "$O/cand3/run"
} | tee "$O/fsc-gates.txt"
[[ $(grep -c 'strict=PASS' "$O/fsc-gates.txt") == 6 ]]
echo V11_QUALIFICATION_PASS
