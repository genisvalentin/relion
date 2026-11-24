#!/usr/bin/env bash
# I47 L2-SMOKE: sub200 beta-gal MPI n3/j4, 3 iterations, same binary.
# Usage: i47_smoke.sh /opt/relion-opt-tools/testbed/runs/I47/<smoke-campaign>
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")
if [[ ${1:-} != --locked ]]; then
    [[ $# == 1 && $1 == "$T/runs/I47/"* && ! -e $1 ]]
    unset GPU_LOCK_ALLOW_BUSY
    exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" --locked "$1"
fi
R=$2
EXE=$T/builds/I47/bin/relion_refine_mpi
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
(cd /; sha256sum -c "$T/runs/I47/build/executables.sha256")
[[ -z $(git -C "$S" diff "$(cat "$T/runs/I47/build/source.sha")" HEAD -- src) ]]
for v in ${!RELION_@}; do unset "$v"; done
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
mkdir -p "$R/tmp"; export TMPDIR=$R/tmp
git -C "$S" rev-parse HEAD > "$R/harness.sha"; cp "$T/runs/I47/build/source.sha" "$R/source.sha"
arm() (
    name=$1; shift
    out=$R/$name; mkdir -p "$out/reports"
    for kv in "$@"; do export "${kv//@OUT@/$out}"; done
    env | grep '^RELION_' | sort > "$out/env.txt" || :
    cd "$P"
    mpirun --allow-run-as-root -n 3 "$EXE" --i "$T/fixtures/sub200.star" \
        --ref Refine3D/job019/run_class001.mrc --o "$out/run" --K 1 --iter 3 \
        --tau2_fudge 1 --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
        --oversampling 1 --offset_range 5 --offset_step 2 --sym C1 --healpix_order 3 --ini_high 12 \
        --gpu 0 --j 4 --pool 10 --preread_images --dont_combine_weights_via_disc --random_seed 1 --pad 1 --ctf \
        > "$out/refine.log" 2>&1
    grep -Fq 'Thread 0 on follower 1 mapped to device 0' "$out/refine.log"
    grep -Fq 'Thread 0 on follower 2 mapped to device 0' "$out/refine.log"
    test -s "$out/run_it003_data.star"
    ! grep -q 'Q6 CTF cache: unknown' "$out/refine.log"
)
arm off
arm all-diag RELION_CTF_CACHE=1 RELION_CTF_CACHE_RETENTION=all RELION_CTF_CACHE_DIAGNOSTICS_DIR=@OUT@/reports
arm active-diag RELION_CTF_CACHE=1 RELION_CTF_CACHE_RETENTION=active RELION_CTF_CACHE_DIAGNOSTICS_DIR=@OUT@/reports
arm active-grid RELION_CTF_CACHE=1 RELION_CTF_CACHE_RETENTION=active RELION_CTF_CACHE_GRID_STATS_DIR=@OUT@/reports
arm active-on RELION_CTF_CACHE=1 RELION_CTF_CACHE_RETENTION=active
python3 -B "$S/tests/check_i47_smoke.py" "$R" | tee "$R/check.json"
python3 -B "$T/tools/compare_runs.py" --sym C1 --json "$R/active-on-vs-off.json" \
    "$R/off/run_it003_data.star" "$R/active-on/run_it003_data.star" > "$R/active-on-vs-off.txt"
cat "$R/active-on-vs-off.txt"
printf 'I47_SMOKE_PASS\n' | tee "$R/smoke.pass"
