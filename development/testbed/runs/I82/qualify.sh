#!/bin/bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
K=$T/toolchains/cuda-12.9.1-glibc241
S=$T/runs/I82/screen-r1
B=$T/builds/I82-Mixed
sha=${1:?expected candidate tree}
R=$T/runs/I82/${2:?fresh qualification directory}
D=$T/datasets/EMPIAR-10028/30k
particles=$T/runs/I62/smoke-r1/particles.star
reference=$T/runs/D4/global/trunk/rib/run/run_class001.mrc
exec 9>/tmp/relion-opt-build-or-bench.lock
flock -w 5400 9
[[ $(<"$B/source.tree") == "$sha" && $(<"$S/source.tree") == "$sha" && ! -e $R ]]
(cd "$B" && sha256sum -c executables.sha256)
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
unset EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER NTHREADS LAUNCH SUBSET RELION_EXE
export OPENBLAS_NUM_THREADS=1
export LD_LIBRARY_PATH="$K/lib64"
power() {
    [[ $(</sys/class/power_supply/AC/online) == 1 && $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
}
power
mkdir -p "$R/rib"
cp "$B/source.tree" "$B/executables.sha256" "$R/"
sha256sum "$particles" "$reference" "$D/subset.mrcs" > "$R/rib-inputs.sha256"
# Fresh single-body gold-standard audit. Do not borrow half-maps, patch the
# pruned checkpoint, or run another team's multi-body recipe.
(
    cd "$D"
    "$T/gpu_lock.sh" env RELION_I82_FINE_JOBS=2 RELION_A2_BATCH=0 \
        mpirun --allow-run-as-root -n 3 "$B/bin/relion_refine_mpi" --o "$R/rib/run" \
        --auto_refine --split_random_halves --i "$particles" --ref "$reference" \
        --ini_high 30 --pad 1 --ctf --zero_mask --flatten_solvent --particle_diameter 360 \
        --sym C1 --norm --scale --random_seed 6200 --gpu 0 --j 2 --pool 10 \
        --auto_iter_max 3 --dont_combine_weights_via_disc --healpix_order 3 \
        --auto_local_healpix_order 3 --oversampling 1 --offset_range 3 --offset_step 2
    printf 'EXIT_CODE 0\n'
) > "$R/rib/run.log" 2>&1
python3 "$S/src/tests/check_fine_job_runs.py" "$R/rib/run.log" --min-calls 100
for rank in 1 2; do
    for it in 1 2 3; do
        grep -aq "^I82_FINE_JOBS rank=$rank iter=$it checks=[1-9][0-9]*$" "$R/rib/run.log"
    done
done
if grep -aq 'I49 cuFFT error' "$R/rib/run.log"; then exit 1; fi
printf 'I82_RIB_MPI_AUDIT_PASS %s\n' "$sha"
if [[ ${3:-} == audit-only ]]; then exit 0; fi
# Same binary, same optics and no shadow audit in these timing arms.
for arm in off1 on1 on2 off2 off3 on3; do
    power
    d=$R/$arm
    mkdir "$d"
    opt=()
    if [[ $arm == on* ]]; then opt=(RELION_I82_FINE_JOBS=1); fi
    "$T/gpu_lock.sh" env "${opt[@]}" NTHREADS=8 RELION_BIN="$B/bin" OUTDIR="$d/run" \
        bash "$T/fixtures/L3.sh" > "$d/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$d/run.log"
    test -s "$d/run/run_half1_class001_unfil.mrc"
    test -s "$d/run/run_half2_class001_unfil.mrc"
    python3 "$S/src/tests/check_fourier_box_log.py" "$d/run.log" L3
    bash "$T/tools/postproc.sh" "$d/run"
    awk '/^WALL_SECONDS / {print "'"$arm"' " $0}' "$d/run.log"
done
for n in 1 2 3; do
    python3 "$T/tools/fsc_metrics.py" --gate "$R/off$n/run" "$R/on$n/run"
done | tee "$R/fsc-gates.txt"
printf 'I82_LOCAL_CAMPAIGN_DONE %s\n' "$sha"
