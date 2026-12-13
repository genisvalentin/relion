#!/bin/bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
W=$T/src/wt/I85
B=$T/builds/I85-Mixed
K=$T/toolchains/cuda-12.9.1-glibc241
sha=${1:?exact build commit}
O=$T/runs/I85/${2:?fresh run name}
exec 9>/tmp/relion-opt-build-or-bench.lock
flock -w 1800 9
[[ $(<"$B/source.sha") == "$sha" && ! -e $O ]]
(cd "$B" && sha256sum -c executables.sha256)
for v in ${!RELION_@}; do unset "$v"; done
# The build ships sm_89 SASS, but cuFFT may JIT its own plan kernels (I79).
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET RELION_EXE
export LD_LIBRARY_PATH="$K/lib64"
export OPENBLAS_NUM_THREADS=1
mkdir -p "$O"
cp "$B/source.sha" "$B/executables.sha256" "$O/"
power() {
    [[ $(</sys/class/power_supply/AC/online) == 1 && $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
}
power
"$T/gpu_lock.sh" env RELION_I85_NOISE_GRID=2 NTHREADS=4 RELION_BIN="$B/bin" OUTDIR="$O/g3/run" \
    bash "$T/fixtures/regimes/G3.sh" > "$O/g3.log" 2>&1
python3 "$W/tests/i85_noise_grid.py" "$O/g3.log"
# Live restart on a 360 px ribosome fixture with known split checkpoint and pinned maps.
R=$T/runs/I62/smoke-r1
(cd "$R" && sha256sum -c restart.sha256)
mkdir "$O/rib"
power
(
    cd "$T/datasets/EMPIAR-10028/30k"
    "$T/gpu_lock.sh" env RELION_I85_NOISE_GRID=2 RELION_A2_BATCH=0 \
        mpirun --allow-run-as-root -n 3 "$B/bin/relion_refine_mpi" --o "$O/rib/run" \
        --continue "$R/consensus/run_it001_optimiser.star" --auto_iter_max 3 \
        --dont_combine_weights_via_disc --pool 10 --gpu 0 --j 2
    echo EXIT_CODE 0
) > "$O/rib/run.log" 2>&1
python3 "$W/tests/i85_noise_grid.py" "$O/rib/run.log" --followers 2 --min-iterations 2
if grep -aq 'I49 cuFFT error' "$O/rib/run.log"; then echo 'Unexpected CPU reconstruction fallback'; exit 1; fi
printf 'I85_LIVE_AUDIT_PASS %s\n' "$sha"
if [[ ${3:-} == audit-only ]]; then exit 0; fi
# Pin the same binary for opt-out and default paths. No audit or profiler in timings.
for arm in off1 on1 on2 off2 off3 on3; do
    power
    d=$O/$arm
    mkdir "$d"
    overrides=()
    if [[ $arm == off* ]]; then overrides=(RELION_I85_NOISE_GRID=0); fi
    "$T/gpu_lock.sh" env "${overrides[@]}" NTHREADS=8 RELION_BIN="$B/bin" OUTDIR="$d/run" \
        bash "$T/fixtures/L3.sh" > "$d/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$d/run.log"
    test -s "$d/run/run_half1_class001_unfil.mrc"
    test -s "$d/run/run_half2_class001_unfil.mrc"
    if [[ $arm == off* ]]; then
        if grep -q 'I85_NOISE_GRID' "$d/run.log"; then echo 'I85 opt-out unexpectedly engaged'; exit 1; fi
    else
        grep -aq 'I85_NOISE_GRID .* used=1 audited=0' "$d/run.log"
    fi
    bash "$T/tools/postproc.sh" "$d/run"
    grep '^WALL_SECONDS ' "$d/run.log" | sed "s/^/$arm /"
done
for n in 1 2 3; do
    python3 "$T/tools/fsc_metrics.py" --gate "$O/off$n/run" "$O/on$n/run"
done | tee "$O/fsc-gates.txt"
printf 'I85_LOCAL_CAMPAIGN_DONE %s\n' "$sha"
