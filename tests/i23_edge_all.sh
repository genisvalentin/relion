#!/usr/bin/env bash
# I23 gate 3: run tests/i23_edge.cu on every capture of a qualification campaign and aggregate the
# per-case envelope (worst K1-vs-legacy and K1-vs-K1 agreement over all captures).
# Usage: I21_BUILD_NAME=I23 I21_RUN_NAME=I23 tests/i23_edge_all.sh <campaign-dir> <out-dir> [--locked]
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")
B=$T/builds/${I21_BUILD_NAME:-I23}; RN=${I21_RUN_NAME:-I23}
C=$(realpath "$1"); O=$2
if [[ ${3:-} != --locked ]]; then
    [[ ! -e $O ]] || { echo "$O exists" >&2; exit 2; }
    unset GPU_LOCK_ALLOW_BUSY; export I21_BUILD_NAME I21_RUN_NAME
    exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$C" "$O" --locked
fi
SHA=$(git -C "$S" rev-parse HEAD)
[[ $(cat "$T/runs/$RN/build/source.sha") == "$SHA" ]] || { echo "build is not of HEAD $SHA" >&2; exit 2; }
(cd / && sha256sum -c "$T/runs/$RN/build/executables.sha256") > /dev/null
mkdir -p "$O"; printf '%s\n' "$SHA" > "$O/source.sha"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
fail=0
for c in "$C"/*-on/capture/rank*-call*.bin; do
    reg=$(basename "$(dirname "$(dirname "$c")")"); reg=${reg%-on}
    n=$(basename "${c%.bin}")
    "$B/bin/i23_edge" "$c" "$O/$reg-$n.json" > "$O/$reg-$n.log" 2>&1 || fail=1
done
python3 -B "$S/tests/i23_edge_summary.py" "$O" > "$O/summary.md" || fail=1
cat "$O/summary.md"
exit $fail
