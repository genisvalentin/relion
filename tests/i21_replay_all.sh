#!/usr/bin/env bash
# Replay every capture of a qualification campaign with the current replay binary and write receipts.
# Usage: tests/i21_replay_all.sh <campaign-dir> [--locked]   (takes the build/benchmark and GPU locks)
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")
B=$T/builds/${I21_BUILD_NAME:-I21-capture}; RN=${I21_RUN_NAME:-I21}
R=$(realpath "$1")
if [[ ${2:-} != --locked ]]; then
    unset GPU_LOCK_ALLOW_BUSY
    exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" env I21_BUILD_NAME=${I21_BUILD_NAME:-} I21_RUN_NAME=${I21_RUN_NAME:-} REGIMES="${REGIMES:-}" bash "$0" "$R" --locked
fi
SHA=$(git -C "$S" rev-parse HEAD)
[[ $(cat "$T/runs/$RN/build/source.sha") == "$SHA" ]] || { echo "replay build is not of HEAD $SHA" >&2; exit 2; }
(cd / && sha256sum -c "$T/runs/$RN/build/executables.sha256") > "$R/executables.replay.check"
printf '%s\n' "$SHA" > "$R/replay-source.sha"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
fail=0
for regime in ${REGIMES:-G3 L5}; do
    : > "$R/$regime-replay.log"
    for c in "$R/$regime-on/capture"/rank*-call*.bin; do
        [[ -f $c ]] || continue
        "$B/bin/i21_replay" "$c" "${c%.bin}.receipt.json" 3 >> "$R/$regime-replay.log" 2>&1 || fail=1
    done
    cat "$R/$regime-replay.log"
done
python3 -B "$S/tests/i21_receipt.py" "$R" "$(cat "$R/source.sha")" "$B" > "$R/receipt.summary.json" || fail=1
cat "$R/receipt.summary.json"
exit $fail
