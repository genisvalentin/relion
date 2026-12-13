#!/bin/bash
# Compile the H9 replay harness with the production CUDA flags of builds/BP8 (takes both locks).
set -eu
T=/opt/relion-opt-tools/testbed; SRC=$T/src/wt/H9
flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh /opt/cuda/current/bin/nvcc --default-stream per-thread -Xcompiler -fopenmp -O3 -std=c++17 \
  --generate-code=arch=compute_89,code=[compute_89,sm_89] -Xcompiler -march=x86-64-v3,-ffp-contract=off \
  -DACC_CPU=1 -DACC_CUDA=2 -DACC_HIP=3 -D_CUDA_ENABLED -DRELION_A2_BATCH_ENABLED -I$SRC -I/usr/lib/x86_64-linux-gnu/openmpi/include -I/usr/lib/x86_64-linux-gnu/openmpi/include/openmpi \
  -o $T/runs/X10/wp/h9/h9_replay $SRC/tests/h9_replay.cu -lcufft -lcublas
echo H9_BUILD_OK
