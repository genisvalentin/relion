#!/usr/bin/env bash
set -euo pipefail
TB=/opt/relion-opt-tools/testbed
SRC=$TB/src/wt/I21
BUILD=$TB/builds/I21-capture
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock -x 8
FLAGS=$BUILD/src/apps/CMakeFiles/refine_mpi.dir/flags.make
python3 - "$FLAGS" "$SRC" "$BUILD" <<'PY'
import pathlib,shlex,subprocess,sys
flags,src,build=map(pathlib.Path,sys.argv[1:])
vals={}
for line in flags.read_text().splitlines():
 if ' = ' in line:
  k,v=line.split(' = ',1); vals[k]=v
def arr(k): return shlex.split(vals.get(k,''))
# Reuse project CUDA defines/includes while excluding host-only compile switches.
defs=[x for x in arr('CXX_DEFINES') if x not in ('-DACC_DOUBLE_PRECISION',)]
incs=arr('CXX_INCLUDES')+[f'-I{src}',f'-I{build}']
cmd=['/opt/cuda/current/bin/nvcc','-std=c++17','-arch=sm_89','--default-stream','per-thread','-Xcompiler','-fopenmp','-DTIMING','-DCUDA_BENCHMARK',*defs,*incs,str(src/'tests/i21_replay.cu'),'-o',str(build/'bin/i21_replay')]
(build/'bin').mkdir(parents=True,exist_ok=True)
print('NVCC_CMD',' '.join(shlex.quote(x) for x in cmd),flush=True)
subprocess.run(cmd,check=True)
PY
RECEIPT=$TB/runs/I21/build
mkdir -p "$RECEIPT"
git -C "$SRC" rev-parse HEAD > "$RECEIPT/source.sha"
/opt/cuda/current/bin/cuobjdump --list-elf "$BUILD/bin/relion_refine_mpi" > "$RECEIPT/refine_mpi.cubins.txt"
grep -q 'sm_89' "$RECEIPT/refine_mpi.cubins.txt"
sha256sum "$BUILD/bin/relion_refine" "$BUILD/bin/relion_refine_mpi" "$BUILD/bin/i21_replay" > "$RECEIPT/binaries.sha256"
printf 'native build and replay compile completed under shared lock\nsource=%s\n' "$(cat "$RECEIPT/source.sha")" > "$RECEIPT/build.receipt"

RECEIPT=$TB/runs/I21/build
mkdir -p "$RECEIPT"
git -C "$SRC" rev-parse HEAD > "$RECEIPT/source.sha"
/opt/cuda/current/bin/cuobjdump --list-elf "$BUILD/bin/relion_refine_mpi" > "$RECEIPT/refine_mpi.cubins.txt"
grep -q sm_89 "$RECEIPT/refine_mpi.cubins.txt"
sha256sum "$BUILD/bin/relion_refine" "$BUILD/bin/relion_refine_mpi" "$BUILD/bin/i21_replay" > "$RECEIPT/binaries.sha256"
printf 'source=%s\n' "$(cat "$RECEIPT/source.sha")" > "$RECEIPT/build.receipt"
