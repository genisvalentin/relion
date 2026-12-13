#!/usr/bin/env bash
# Counter collection only: Nsight Compute replays kernels; do not use elapsed times as benchmarks.
set -euo pipefail
cd /opt/relion-opt-tools/testbed
T=$PWD; R=$T/runs/I38-local-counters; CUDA=/opt/cuda/current
export LD_LIBRARY_PATH=$CUDA/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export RELION_BIN=$T/builds/INT2-bench/bin RELION_EXE=relion_refine SUBSET=sub200 NTHREADS=4
export TMPDIR=$T/tmp CUDA_MPS_PIPE_DIRECTORY=$R/no-mps
unset LAUNCH EXTRA_FLAGS GPU_LOCK_ALLOW_BUSY RELION_D2C_IMPL RELION_D2C_CHECK RELION_D2C_DBG RELION_BP_IMPL RELION_WAVG_IMPL RELION_ACC_SERIAL
mkdir -p "$TMPDIR"
sha256sum -c "$R/binary.sha256"
[[ $(git -C src/wt/INT2 rev-parse HEAD) == $(<"$R/source.txt") ]]
for kernel in cuda_kernel_diff2_fine cuda_kernel_backproject3D_tiled cuda_kernel_wavg_tiled; do
    export OUTDIR=$R/$kernel
    mkdir "$OUTDIR"  # reject stale outputs
    flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" "$CUDA/bin/ncu" \
        --target-processes all --kernel-name-base function --kernel-name "$kernel" \
        --launch-count 6 --replay-mode kernel \
        --section LaunchStats --section Occupancy --section SpeedOfLight \
        --section SchedulerStats --section WarpStateStats --section MemoryWorkloadAnalysis \
        --export "$OUTDIR/compute" bash "$T/fixtures/regimes/L5.sh" > "$OUTDIR/profile.log" 2>&1
    grep -Fxq 'EXIT_CODE 0' "$OUTDIR/profile.log"
    test -s "$OUTDIR/run_it001_data.star"
    test -s "$OUTDIR/run_it001_class001.mrc"
    test -s "$OUTDIR/compute.ncu-rep"
    "$CUDA/bin/ncu" --import "$OUTDIR/compute.ncu-rep" --page details > "$OUTDIR/details.txt"
    "$CUDA/bin/ncu" --import "$OUTDIR/compute.ncu-rep" --page raw --csv > "$OUTDIR/raw.csv"
    grep -Fq "$kernel" "$OUTDIR/raw.csv"
    sha256sum -c "$R/binary.sha256"
done
printf 'CAPTURE_EXIT=0\n'
