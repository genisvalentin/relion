#!/usr/bin/env bash
# Diagnostic only: shorten the pinned L3 recipe without changing the first two expectations.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=$(realpath -m "${1:?fresh directory required}")
B=${2:-H14c}
shift 2
[[ ! -e $D && $(< /sys/class/power_supply/AC/online) == 1 ]]
mkdir -p "$D/run"
(cd "$T/builds/$B" && cat source.sha && sha256sum -c executables.sha256) > "$D/build.txt"
unset NRANKS EXTRA_FLAGS POOL PREREAD RANK_WRAPPER INI_HIGH LOCAL_ORDER GPU_LOCK_ALLOW_BUSY
for v in ${!RELION_@}; do unset "$v"; done
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export NTHREADS=8 OPENBLAS_NUM_THREADS=1 RELION_BIN="$T/builds/$B/bin" OUTDIR="$D/run" TMPDIR="$D"
export EXTRA_FLAGS="${PROBE_EXTRA_FLAGS:---auto_iter_max 2}"
export TRACE_OUT="$D/trace"
export TRACE_MODE="${TRACE_MODE:-cuda,nvtx}"
if [[ $TRACE_MODE != none ]]; then
  export RANK_WRAPPER="$D/wrap.sh"
  cat > "$RANK_WRAPPER" <<'WRAP'
#!/usr/bin/env bash
if [[ ${OMPI_COMM_WORLD_RANK:-} == 1 ]]; then
  exec /opt/cuda/current/bin/nsys profile -t "$TRACE_MODE" -s none --cpuctxsw=none -o "$TRACE_OUT" "$@"
fi
exec "$@"
WRAP
  chmod +x "$RANK_WRAPPER"
fi
printf '%s\n' "BUILD=$B" "EXTRA_FLAGS=$EXTRA_FLAGS" "TRACE_MODE=$TRACE_MODE" "$@" > "$D/arm.txt"
flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" env RELION_NVTX_STAGES=1 RELION_MSTEP_TIMERS=1 RELION_H8_MEMPROBE=1 "$@" bash "$T/fixtures/L3.sh" > "$D/run.log" 2>&1
rc=$(awk '/^EXIT_CODE [0-9]+$/ {print $2}' "$D/run.log")
[[ $rc =~ ^[0-9]+$ ]]
grep -aE '^(H8_MEMPROBE|WALL_SECONDS|EXIT_CODE)|Caught signal|cudaEventRecord' "$D/run.log" || true
python3 - "$D" <<'PY'
from pathlib import Path
import sys
base = Path(sys.argv[1]); (base / 'deleted_files.txt').write_text(''.join(f'{p}\n' for p in sorted(base.rglob('run_it*.mrc'))))
PY
bash "$T/tools/clean_run.sh" "$D"
exit "$rc"
