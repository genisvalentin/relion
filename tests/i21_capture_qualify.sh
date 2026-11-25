#!/usr/bin/env bash
# I21 GPU qualification: capture-off/on parity and replay of every capture.
# Usage: tests/i21_capture_qualify.sh /opt/relion-opt-tools/testbed/runs/I21/<fresh-campaign>
# Takes the build/benchmark lock and the GPU lock once, then runs everything inside.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")
BN=${I21_BUILD_NAME:-I21-capture}; RN=${I21_RUN_NAME:-I21}
B=$T/builds/$BN
# I23: REGIMES selects the regime specs (default G3 and L5 as in I21).
REGIMES=${REGIMES:-G3 L5}
if [[ ${1:-} != --locked ]]; then
    [[ $# == 1 && $1 == "$T/runs/$RN/"* && ! -e $1 ]] || { echo "need a fresh $T/runs/$RN/<campaign>" >&2; exit 2; }
    unset GPU_LOCK_ALLOW_BUSY; export I21_BUILD_NAME I21_RUN_NAME REGIMES
    exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" --locked "$1"
fi
R=$2
mkdir -p "$R/tmp"
for v in ${!RELION_@}; do unset "$v"; done
export TMPDIR=$R/tmp LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
export RELION_BIN=$B/bin SUBSET=sub200 NTHREADS=4

# Provenance: committed clean source identical to the built source.
SHA=$(git -C "$S" rev-parse HEAD)
[[ -z $(git -C "$S" status --porcelain -- src tests) ]] || { echo "dirty source tree" >&2; exit 2; }
[[ $(cat "$T/runs/$RN/build/source.sha") == "$SHA" ]] || { echo "build is not of HEAD $SHA" >&2; exit 2; }
(cd / && sha256sum -c "$T/runs/$RN/build/executables.sha256") > "$R/executables.check"
printf '%s\n' "$SHA" > "$R/source.sha"
[[ -z $(nvidia-smi --query-compute-apps=pid --format=csv,noheader) ]] || { echo "GPU busy" >&2; exit 2; }

arm() {  # regime exe launcher name [capture]
    local regime=$1 exe=$2 launcher=$3 name=$4 capture=${5:-}
    local d=$R/$regime-$name
    mkdir -p "$d"
    (
        export OUTDIR=$d/run RELION_EXE=$exe LAUNCH=$launcher
        if [[ -n $capture ]]; then
            export RELION_D2C_CAPTURE_DIR=$d/capture RELION_D2C_CAPTURE_MAX=8 RELION_D2C_CAPTURE_SOURCE_SHA=$SHA
        fi
        env | grep '^RELION_' | sort > "$d/env.txt" || :
        bash "$T/fixtures/regimes/$regime.sh"
    ) > "$d/run.log" 2>&1
    grep -q '^EXIT_CODE 0$' "$d/run.log"
    grep -Fq 'mapped to device 0' "$d/run.log"
    test -s "$d/run/run_it001_data.star"
}

compare() {  # regime a b
    python3 -B "$T/tools/compare_runs.py" --sym C1 --json "$R/$1-$3-vs-$2.json" \
        "$R/$1-$2/run/run_it001_data.star" "$R/$1-$3/run/run_it001_data.star" > "$R/$1-$3-vs-$2.txt"
}

declare -A SPEC=([G3]='G3|relion_refine|' [L4]='L4|relion_refine|' [G2]='G2|relion_refine|' [L5]='L5|relion_refine_mpi|mpirun --allow-run-as-root -n 3')
for r in $REGIMES; do
    spec=${SPEC[$r]}
    IFS='|' read -r regime exe launcher <<< "$spec"
    arm "$regime" "$exe" "$launcher" off
    arm "$regime" "$exe" "$launcher" on capture
    arm "$regime" "$exe" "$launcher" off2
    compare "$regime" off off2   # run-to-run floor (split-K atomics)
    compare "$regime" off on     # capture must not change results beyond that floor
    ls "$R/$regime-on/capture"/rank*-call*.bin > /dev/null || { echo "$regime: no captures" >&2; exit 1; }
done

bash "$S/tests/i21_replay_all.sh" "$R" --locked
