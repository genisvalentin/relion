#!/bin/bash
# Fast RELION auto-refine recipe (testbed result relion-opt-v1, 4.39x on beta-gal 4501 particles, RTX 2000 Ada 8 GB).
# Usage: run_fast_refine.sh <relion_refine_mpi args...>   (pass your normal auto-refine arguments; this adds the speed settings)
#   Build: /opt/relion-opt-tools/testbed/builds/INT2-bench (git tag relion-opt-v1 = branch opt/int2)
#   NRANKS (default 5 = 1 leader + 4 followers sharing one GPU via MPS), NTHREADS (default 4).
set -euo pipefail
BIN=${RELION_BIN:-/opt/relion-opt-tools/testbed/builds/INT2-bench/bin}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export CUDA_MPS_PIPE_DIRECTORY=${CUDA_MPS_PIPE_DIRECTORY:-/tmp/mps} CUDA_MPS_LOG_DIRECTORY=${CUDA_MPS_LOG_DIRECTORY:-/tmp/mpslog}
mkdir -p "$CUDA_MPS_PIPE_DIRECTORY" "$CUDA_MPS_LOG_DIRECTORY"
nvidia-cuda-mps-control -d 2>/dev/null || true
trap 'echo quit | nvidia-cuda-mps-control >/dev/null 2>&1 || true' EXIT
mpirun --allow-run-as-root -n ${NRANKS:-5} "$BIN/relion_refine_mpi" "$@" \
  --j ${NTHREADS:-4} --pad 1 --maximum_angular_sampling 0.5 --auto_resol_angles --maxsig 100
