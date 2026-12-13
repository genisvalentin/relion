#!/usr/bin/env bash
# Diagnostic only: inspect kernel dispatch from the Pascal-only binary on Ada PTX JIT.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
B=$T/builds/C1-Pascal60
TK=$T/toolchains/cuda-12.9.1-glibc241
NS=/opt/cuda/current/bin/nsys
D=$(realpath -m "${1:?fresh output directory required}")
L=/tmp/relion-opt-build-or-bench.lock
[[ ! -e $D && $(</sys/class/power_supply/AC/online) == 1 ]]
(cd "$B" && sha256sum -c executables.sha256)
mkdir -p "$D"
export OPENBLAS_NUM_THREADS=1 NTHREADS=4 LD_LIBRARY_PATH="$TK/lib"
unset LAUNCH SUBSET EXTRA_FLAGS GPU_LOCK_ALLOW_BUSY CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for v in ${!RELION_@}; do unset "$v"; done
flock "$L" "$T/gpu_lock.sh" env RELION_BIN="$B/bin" OUTDIR="$D/run" \
  RELION_BP8=1 RELION_BB7_BPAGG=1 LAUNCH="$NS profile -t cuda -s none --cpuctxsw=none --stats=false -o $D/trace" \
  bash "$T/fixtures/regimes/L5.sh" > "$D/run.log" 2>&1
grep -qx 'EXIT_CODE 0' "$D/run.log"
flock "$L" "$NS" export --type sqlite --output "$D/trace.sqlite" "$D/trace.nsys-rep" > "$D/export.log" 2>&1
flock "$L" python3 - "$D/trace.sqlite" <<'PY' | tee "$D/backproject-kernels.txt"
import re,sqlite3,sys
with sqlite3.connect(f'file:{sys.argv[1]}?mode=ro', uri=True) as c:
    rows = c.execute('''SELECT s.value, count(*) FROM CUPTI_ACTIVITY_KIND_KERNEL k
      JOIN StringIds s ON s.id=k.mangledName WHERE s.value LIKE '%backproject%'
      GROUP BY s.value ORDER BY s.value''').fetchall()
for name,n in rows:
    print(n,name)
assert any(re.search(r'backproject3D_tiledILb[01]ELi\d+ELb0EE', name) for name,_ in rows)
assert not any('backproject3D_bp8' in name or re.search(r'backproject3D_tiledILb[01]ELi\d+ELb1EE', name) for name,_ in rows)
print('C1_PASCAL_SCALAR_DISPATCH_PASS')
PY
