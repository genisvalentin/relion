#!/usr/bin/env bash
# Build the H15 candidate without modifying the pinned v10 build.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/H15
B=$T/builds/H15Lifetime
sha=b779f5978ae3b56de4e4c58f8e43870c0913c66f
if [[ ${1:-} != locked ]]; then
  unset GPU_LOCK_ALLOW_BUSY
  exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" locked
fi
export PATH=/opt/cuda/current/bin:$PATH
check_source() {
  [[ $(git -C "$S" rev-parse HEAD) == "$sha" && -z $(git -C "$S" status --porcelain) ]]
}
check_source
mkdir -p "$B"
cd "$B"
cmake "$S" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA_ARCH=89 -DCMAKE_CUDA_ARCHITECTURES=75 \
  -DCUDA_TOOLKIT_ROOT_DIR=/opt/cuda/current -DALTCPU=OFF -DDoublePrec_ACC=OFF -DFETCH_WEIGHTS=OFF > cmake.log 2>&1
cmake --build . -j 12 --target refine refine_mpi > build.log 2>&1
check_source
printf '%s\n' "$sha" > source.sha
sha256sum bin/relion_refine bin/relion_refine_mpi > executables.sha256
sha256sum -c executables.sha256
python3 "$T/runs/H15/test-stream-lifetime.py" "$S" "$B" "$T/runs/H15/unit-green/test" | tee "$T/runs/H15/unit-green.out"
