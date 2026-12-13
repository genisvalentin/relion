#!/usr/bin/env bash
# Independent basis oracle and software-only fine scoring on two disjoint samples.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
T=/opt/relion-opt-tools/testbed
D=$(realpath -m "${1:?fresh report required}")
L=/tmp/relion-opt-build-or-bench.lock
[[ ! -e $D ]]
mkdir -p "$D"
export OPENBLAS_NUM_THREADS=1
nvidia-smi --query-gpu=name,compute_cap,driver_version --format=csv,noheader > "$D/hardware.txt"
flock "$L" "$T/gpu_lock.sh" bash -c '
  set -euo pipefail
  /opt/cuda/current/bin/nvcc -arch=sm_89 -O3 texture_probe.cu -o "$1/texture_probe"
  python3 texture_basis.py "$1/texture_probe" "$1/basis" --verify-ada | tee "$1/basis.json"
' _ "$D"
flock "$L" python3 -m unittest -v test_replay_fine test_replay_diff2 2>&1 | tee "$D/tests.txt"
for first in 250 700; do
  root=fine-diff2-v1
  [[ $first != 700 ]] || root=fine-diff2-ada-700
  flock "$L" python3 audit-fine-inventory.py "$root" > "$D/inventory-$first.jsonl"
  for regime in G3 L5; do
    R=$root/$regime
    grep -qx 'EXIT_CODE 0' "$R/run.log"
    grep -qx 'I07_FINE_REDUCER_PILOT_PASS' "$R/reducer.txt"
    flock "$L" python3 replay_diff2.py "$R/fine" "$R/coarse" --first "$first" --interpolation ada > "$D/$regime-$first.txt"
    grep -qx I07_FINE_DIFF2_REPLAY_PASS "$D/$regime-$first.txt"
    printf 'I07_ADA_FINE_PASS %s start=%s\n' "$regime" "$first"
  done
done
