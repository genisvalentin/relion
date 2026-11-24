#!/usr/bin/env bash
set -euo pipefail
TB=/opt/relion-opt-tools/testbed
SRC=$TB/src/wt/I21
BUILD=$TB/builds/I21-capture
OUT=${1:-$TB/runs/I21/qualify-$(date -u +%Y%m%dT%H%M%SZ)}
mkdir -p "$OUT"
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock -x 8
export TMPDIR="$TB/tmp" LD_LIBRARY_PATH="/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}"
export RELION_BIN="$BUILD/bin" NTHREADS=4 SUBSET=sub200
# Use one serial global and one MPI local regime; preserve fixtures and unique output dirs.
for spec in 'G3:relion_refine:' 'L5:relion_refine_mpi:mpirun --allow-run-as-root -n 3'; do
  IFS=: read -r regime exe launcher <<<"$spec"
  export RELION_EXE="$exe" LAUNCH="$launcher"
  for arm in plain off on; do
    d="$OUT/$regime-$arm"; mkdir -p "$d"
    export OUTDIR="$d/run"
    unset RELION_D2C_CAPTURE_DIR RELION_D2C_CAPTURE_MAX
    if [[ $arm == on ]]; then export RELION_D2C_CAPTURE_DIR="$d/capture" RELION_D2C_CAPTURE_MAX=8; mkdir -p "$RELION_D2C_CAPTURE_DIR"; fi
    (cd "$TB" && flock /tmp/relion-opt-build-or-bench.lock "$TB/gpu_lock.sh" bash "fixtures/regimes/$regime.sh") >"$d/run.log" 2>&1
  done
  python3 "$TB/tools/compare_runs.py" "$OUT/$regime-plain/run/run_data.star" "$OUT/$regime-off/run/run_data.star" --json "$OUT/$regime-off-vs-plain.json"
  for cap in "$OUT/$regime-on"/capture/*.bin; do [[ -f "$cap" ]] || continue; "$BUILD/bin/i21_replay" "$cap"; done
done
python3 - "$OUT" "$SRC" "$BUILD" <<'PY2'
import hashlib,json, pathlib,subprocess,sys
out,src,build=map(pathlib.Path,sys.argv[1:]); sha=subprocess.check_output(['git','-C',str(src),'rev-parse','HEAD'],text=True).strip()
files=[]
for p in sorted(out.rglob('*')):
 if p.is_file(): files.append({'path':str(p.relative_to(out)),'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
for binary in [build/'bin/relion_refine',build/'bin/relion_refine_mpi',build/'bin/i21_replay']:
 if binary.exists(): files.append({'path':str(binary),'sha256':hashlib.sha256(binary.read_bytes()).hexdigest()})
(out/'receipt.json').write_text(json.dumps({'source_sha':sha,'files':files},indent=2)+'\n')
PY2
