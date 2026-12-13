#!/usr/bin/env bash
#
# run_regime.sh -- run a RELION regime script reproducibly and time it.
#
# Usage:
#   run_regime.sh INSTALL_PREFIX REGIME_SCRIPT TAG [REPEATS]
#                 [--repeats N] [--dry-run]
#
# Arguments / environment:
#   INSTALL_PREFIX   RELION install prefix; the binary dir is $INSTALL_PREFIX/bin,
#                    exported to the regime script as $RELION_BIN.
#   REGIME_SCRIPT    bash script that runs one regime; it must use the env vars
#                    $RELION_BIN and $OUTDIR (output goes in $OUTDIR).
#   TAG              run tag; results land in
#                    <runs>/TAG/<regime_name>/repN  (regime_name = script basename
#                    without the .sh suffix).
#   REPEATS          number of timed repeats (default 3).  One warm-up run is
#                    always performed first and discarded.
#   SRC_DIR          (optional) env var; if set, its `git rev-parse HEAD` is stored
#                    as the build SHA.
#
# Behaviour:
#   * takes the GPU lock with `flock <runs>/../gpu.lock`;
#   * unless --dry-run, refuses to start if nvidia-smi reports another compute
#     process on the GPU;
#   * logs nvidia-smi clocks.sm/temperature.gpu/power.draw every 500 ms to
#     <rundir>/gpu.csv during each timed repeat;
#   * captures stdout/stderr, wall time, parses the -DTIMING timer table with
#     parse_timers.py;
#   * writes result.json with tag, git SHA, median and IQR of wall time and of
#     each timer across repeats, plus GPU clock stats.
#
# --dry-run: skip the GPU checks and nvidia-smi logging (still takes the flock,
#            so locking and the JSON pipeline can be tested on a dummy regime).
#
set -uo pipefail

TOOLS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TESTBED="$(cd "$TOOLS/.." && pwd)"
RUNS="$TESTBED/runs"
GPULOCK="$TESTBED/gpu.lock"
PY="${PYTHON:-python3}"

DRY_RUN=0
REPEATS=3
POSITIONAL=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    --repeats) REPEATS="$2"; shift 2 ;;
    -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
    *) POSITIONAL+=("$1"); shift ;;
  esac
done

if [[ ${#POSITIONAL[@]} -lt 3 ]]; then
  echo "usage: run_regime.sh INSTALL_PREFIX REGIME_SCRIPT TAG [REPEATS] [--repeats N] [--dry-run]" >&2
  exit 2
fi
INSTALL_PREFIX="${POSITIONAL[0]}"
REGIME_SCRIPT="${POSITIONAL[1]}"
TAG="${POSITIONAL[2]}"
if [[ ${#POSITIONAL[@]} -ge 4 ]]; then REPEATS="${POSITIONAL[3]}"; fi

if [[ ! -f "$REGIME_SCRIPT" ]]; then
  echo "ERROR: regime script not found: $REGIME_SCRIPT" >&2; exit 2
fi
REGIME_NAME="$(basename "$REGIME_SCRIPT")"; REGIME_NAME="${REGIME_NAME%.sh}"
RUNBASE="$RUNS/$TAG/$REGIME_NAME"
mkdir -p "$RUNBASE"

export RELION_BIN="$INSTALL_PREFIX/bin"

echo "== run_regime.sh =="
echo "  install_prefix : $INSTALL_PREFIX"
echo "  regime         : $REGIME_NAME ($REGIME_SCRIPT)"
echo "  tag            : $TAG"
echo "  repeats        : $REPEATS"
echo "  dry_run        : $DRY_RUN"
echo "  run base       : $RUNBASE"

# ---- git SHA ---------------------------------------------------------------
GIT_SHA=""
if [[ -n "${SRC_DIR:-}" ]] && command -v git >/dev/null 2>&1; then
  GIT_SHA="$(git -C "$SRC_DIR" rev-parse HEAD 2>/dev/null || true)"
fi

# ---- GPU lock --------------------------------------------------------------
exec 200>"$GPULOCK"
if ! flock -w 3660 200; then
  echo "ERROR: could not acquire GPU lock $GPULOCK within 3660 s" >&2
  exit 4
fi
echo "  acquired GPU lock: $GPULOCK"

# ---- refuse if GPU busy ----------------------------------------------------
if [[ "$DRY_RUN" == "0" ]]; then
  if command -v nvidia-smi >/dev/null 2>&1; then
    PROCS="$(nvidia-smi --query-compute-apps=pid,process_name,used_memory \
              --format=csv,noheader 2>/dev/null | sed '/^$/d')"
    if [[ -n "$PROCS" ]]; then
      echo "ERROR: refusing to start, another compute process is on the GPU:" >&2
      echo "$PROCS" >&2
      exit 3
    fi
  fi
fi

set +e
FAILED=0

run_one () {   # $1 = outdir, $2 = label
  local outdir="$1"; local label="$2"
  mkdir -p "$outdir"
  local stdout="$outdir/stdout.txt"; local stderr="$outdir/stderr.txt"
  export OUTDIR="$outdir"

  local sampler_pid=""
  if [[ "$DRY_RUN" == "0" ]] && command -v nvidia-smi >/dev/null 2>&1; then
    nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw \
      --format=csv,noheader,nounits -lms 500 > "$outdir/gpu.csv" 2>/dev/null &
    sampler_pid=$!
  fi

  local t0 t1 wall
  t0="$($PY -c 'import time;print(time.time())')"
  bash "$REGIME_SCRIPT" >"$stdout" 2>"$stderr"
  local rc=$?
  t1="$($PY -c 'import time;print(time.time())')"
  wall="$($PY -c "print($t1-$t0)")"

  if [[ -n "$sampler_pid" ]]; then
    kill "$sampler_pid" 2>/dev/null; wait "$sampler_pid" 2>/dev/null
  fi
  echo "$wall" > "$outdir/wall.txt"
  echo "$rc" > "$outdir/rc.txt"
  echo "  [$label] wall=${wall}s rc=${rc}"
  return 0
}

echo "-- warm-up (discarded) --"
run_one "$RUNBASE/warmup" warmup

for rep in $(seq 1 "$REPEATS"); do
  echo "-- repeat $rep/$REPEATS --"
  run_one "$RUNBASE/rep$rep" "rep$rep"
done

# ---- aggregate -------------------------------------------------------------
export RUNBASE REPEATS DRY_RUN TAG REGIME_NAME REGIME_SCRIPT INSTALL_PREFIX GIT_SHA TOOLS
"$PY" - <<'PYEOF'
import json, os, sys
sys.path.insert(0, os.environ["TOOLS"])

runbase = os.environ["RUNBASE"]
repeats = int(os.environ["REPEATS"])
dry = int(os.environ["DRY_RUN"]) == 1
import numpy as np

def stats(vals):
    a = np.asarray(vals, dtype=float)
    if a.size == 0:
        return None
    return {"n": int(a.size), "median": float(np.median(a)),
            "iqr": float(np.percentile(a, 75) - np.percentile(a, 25)),
            "min": float(a.min()), "max": float(a.max()),
            "values": [float(v) for v in a]}

walls, timers, per_iter, run_dirs = [], {}, [], []
gpu_rows = []
ok = True
for rep in range(1, repeats + 1):
    d = os.path.join(runbase, "rep%d" % rep)
    run_dirs.append(d)
    wf = os.path.join(d, "wall.txt")
    if os.path.exists(wf):
        walls.append(float(open(wf).read().strip()))
    rcf = os.path.join(d, "rc.txt")
    if os.path.exists(rcf) and open(rcf).read().strip() not in ("0", ""):
        ok = False
    tjson = os.path.join(d, "timers.json")
    stdout = os.path.join(d, "stdout.txt")
    if not os.path.exists(tjson) and os.path.exists(stdout):
        try:
            import parse_timers as pt
            text = open(stdout, errors="replace").read()
            t, us, n = pt.parse_timers(text)
            pi = pt.parse_per_iteration(text)
            json.dump({"timers": t, "microsec_per_operation": us,
                       "n_tables": n, "per_iteration_seconds": pi},
                      open(tjson, "w"), indent=2)
        except Exception as e:
            pass
    if os.path.exists(tjson):
        td = json.load(open(tjson))
        for k, v in td.get("timers", {}).items():
            timers.setdefault(k, []).append(v)
        per_iter.append(td.get("per_iteration_seconds", []))
    gc = os.path.join(d, "gpu.csv")
    if os.path.exists(gc):
        for line in open(gc):
            parts = [p.strip() for p in line.strip().split(",")]
            if len(parts) == 3 and all(p != "" for p in parts):
                try:
                    gpu_rows.append([float(x) for x in parts])
                except ValueError:
                    pass

result = {
    "tag": os.environ["TAG"],
    "regime": os.environ["REGIME_NAME"],
    "regime_script": os.environ["REGIME_SCRIPT"],
    "install_prefix": os.environ["INSTALL_PREFIX"],
    "relion_bin": os.environ.get("RELION_BIN", ""),
    "repeats": repeats,
    "dry_run": dry,
    "git_sha": os.environ.get("GIT_SHA", ""),
    "success": ok and len(walls) == repeats,
    "wall_time_seconds": stats(walls),
    "timers_seconds": {k: stats(v) for k, v in sorted(timers.items())},
    "per_iteration_seconds": per_iter,
    "run_dirs": run_dirs,
}
if gpu_rows:
    g = np.asarray(gpu_rows, dtype=float)
    result["gpu"] = {
        "sm_clock_mhz": stats(g[:, 0]),
        "temperature_c": stats(g[:, 1]),
        "power_w": stats(g[:, 2]),
        "n_samples": int(g.shape[0]),
    }
else:
    result["gpu"] = None

out = os.path.join(runbase, "result.json")
json.dump(result, open(out, "w"), indent=2)
print("wrote %s" % out)
if result["wall_time_seconds"]:
    w = result["wall_time_seconds"]
    print("wall time: median %.3f s  IQR %.3f s (n=%d)" % (w["median"], w["iqr"], w["n"]))
PYEOF

echo "== done =="
