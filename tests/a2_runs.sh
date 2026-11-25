#!/usr/bin/env bash
# A2 harness: run L2 regimes for a list of arms, interleaved per repeat (order reversed on odd repeats), under the
# shared build/bench lock + GPU lock (one acquisition for the whole campaign).
# Usage: a2_runs.sh OUTDIR "REGIMES" REPEATS ARM...
#   ARM = label@builds/X[:VAR=val,VAR=val]   e.g. head@builds/INT3   b8@builds/A2:RELION_A2_BATCH=8
# Optional env: EXTRA_FLAGS (passed to the regime script, same for all arms), MPI=1 (relion_refine_mpi, mpirun -n 3).
# Writes OUTDIR/<R>/<label>/rep<k>/{regime.log,run_*}, OUTDIR/results.tsv (regime label rep wall E thr exit clocks).
set -euo pipefail
T=/opt/relion-opt-tools/testbed
if [[ ${A2_LOCKED:-} != 1 ]]; then
  unset GPU_LOCK_ALLOW_BUSY
  export A2_LOCKED=1
  exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$@"
fi
C=$(realpath -m "$1"); REG=$2; NREP=$3; shift 3; ARMS=("$@")
# per-arm overrides of these (ARM env list) are reset to the campaign value before every arm
G_EXTRA=${EXTRA_FLAGS:-}; G_SUBSET=${SUBSET:-sub1000}; G_NTHREADS=${NTHREADS:-4}; G_MPI=${MPI:-}
mkdir -p "$C"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
for a in "${ARMS[@]}"; do
  b=${a#*@}; b=${b%%:*}
  (cd "$T/$b/bin" && echo "$a $(cat ../source.sha) $(sha256sum relion_refine relion_refine_mpi | awk '{print $1}' | tr '\n' ' ')") >> "$C/arms.txt"
done
[[ -f $C/results.tsv ]] || echo -e "regime\tarm\trep\twall_s\texpectation_s\tdoThreadESP_s\texit\tsm_clock_before\tsm_clock_after\tpstate_reasons_after\tloadavg" > "$C/results.tsv"
for R in $REG; do
  for ((k=1; k<=NREP; k++)); do
    if (( k % 2 == 1 )); then order=("${ARMS[@]}"); else order=(); for ((i=${#ARMS[@]}-1; i>=0; i--)); do order+=("${ARMS[$i]}"); done; fi
    for a in "${order[@]}"; do
      label=${a%%@*}; rest=${a#*@}; build=${rest%%:*}; envs=""; [[ $rest == *:* ]] && envs=${rest#*:}
      for v in ${!RELION_@}; do unset "$v"; done
      export EXTRA_FLAGS=$G_EXTRA SUBSET=$G_SUBSET NTHREADS=$G_NTHREADS MPI=$G_MPI
      export RELION_BIN=$T/$build/bin
      IFS=',' read -ra kv <<< "$envs"; for e in "${kv[@]}"; do [[ -n $e ]] && export "$e"; done
      if [[ ${MPI:-} == 1 ]]; then export RELION_EXE=relion_refine_mpi LAUNCH="mpirun --allow-run-as-root -n 3"; fi
      if [[ ${RELION_A2_SANITIZE:-} == 1 ]]; then export LAUNCH="/opt/cuda/current/bin/compute-sanitizer --tool memcheck --leak-check no --print-limit 20 --error-exitcode 99"; fi
      RS=$T/fixtures/regimes/$R.sh; RN=$R
      if [[ $R == */* ]]; then RS=$R; RN=$(basename "$R" .sh); fi   # regime given as a script path (e.g. tests/regimes/G3ref.sh)
      d=$C/$RN/$label/rep$k; mkdir -p "$d/tmp"
      { env | grep '^RELION_' | sort; echo "EXTRA_FLAGS=$EXTRA_FLAGS SUBSET=$SUBSET NTHREADS=$NTHREADS MPI=$MPI A2_REF_STAR=${A2_REF_STAR:-}"; } > "$d/env.txt"
      clk0=$(nvidia-smi --query-gpu=clocks.sm,temperature.gpu --format=csv,noheader | tr -d ' ')
      rc=0; TMPDIR=$d/tmp OUTDIR=$d/run bash "$RS" > "$d/regime.log" 2>&1 || rc=$?
      clk1=$(nvidia-smi --query-gpu=clocks.sm,temperature.gpu,clocks_event_reasons.active --format=csv,noheader | tr -d ' ')
      wall=$(grep -a WALL_SECONDS "$d/regime.log" | awk '{print $2}' || true)
      E=$(grep -a -m1 '^expectation  ' "$d/regime.log" | awk '{print $3}' || true)
      TH=$(grep -a -m1 '^doThreadExpectationSomeParticles' "$d/regime.log" | awk '{print $3}' || true)
      echo -e "$RN\t$label\t$k\t$wall\t$E\t$TH\t$rc\t${clk0%%,*}\t${clk1%%,*}\t${clk1##*,}\t$(cut -d' ' -f1 /proc/loadavg)" | tee -a "$C/results.tsv"
      find "$d" -name '*.mrcs' -delete; rm -rf "$d/tmp"
      unset RELION_EXE LAUNCH
    done
  done
done
