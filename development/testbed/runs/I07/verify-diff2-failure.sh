#!/usr/bin/env bash
# Re-run the two disjoint-sample failures and preserve the texture-only A/B.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
T=/opt/relion-opt-tools/testbed
D=$(realpath -m "${1:?fresh result directory required}")
[[ ! -e $D ]]
mkdir -p "$D"
export OPENBLAS_NUM_THREADS=1
flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash -c '
  set -euo pipefail
  p=$1
  python3 -m unittest -v test_replay_fine test_replay_diff2
  for r in G3 L5; do
    testroot="fine-diff2-v1/$r"
    status=0
    python3 replay_diff2.py "$testroot/fine" "$testroot/coarse" --first 250 > "$p/$r.json" 2> "$p/$r.err" || status=$?
    [[ $status == 1 ]]
    grep -F "Fine scoring pilot gates failed on 8/8 calls" "$p/$r.err"
  done
  /opt/cuda/current/bin/nvcc -arch=sm_89 -O3 texture_probe.cu -o "$p/texture_probe"
  python3 probe_texture.py fine-diff2-v1 "$p/texture_probe" "$p/scratch" | tee "$p/texture-comparison.jsonl"
' _ "$D"
