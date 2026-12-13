#!/usr/bin/env bash
set -euo pipefail
TB="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${RELION_SRC:-$TB/src/wt/L1-capture}"
BLD="${RELION_BUILD:-$TB/builds/L1-bench}"
APP="$BLD/src/apps"
BIN="$TB/l1bench/replay_diff2"
NVCC="${NVCC:-/opt/cuda/current/bin/nvcc}"
RSP="$APP/CMakeFiles/relion_gpu_util.dir/includes_CUDA.rsp"
FLG="$APP/CMakeFiles/relion_gpu_util.dir/flags.make"
[ -f "$RSP" ] && [ -f "$FLG" ] || { echo "missing CUDA include response/build flags" >&2; exit 2; }
DEFS="$(sed -n 's/^CUDA_DEFINES = //p' "$FLG")"
CUDAFLAGS="$(sed -n 's/^CUDA_FLAGS = //p' "$FLG")"
# Compile in the build's apps directory so the generated includes response file resolves.
CAPTURE_DIR="$(realpath "$1")"
cd "$APP"
OBJ="$TB/l1bench/replay_diff2.o"
$NVCC -ccbin=/usr/bin/g++-14 $DEFS --options-file "$RSP" $CUDAFLAGS -c "$TB/l1bench/replay_diff2.cu" -o "$OBJ"
mpicxx "$OBJ" -o "$BIN" -fopenmp \
  "$BLD/lib/librelion_gpu_util.a" "$BLD/lib/librelion_jaz_gpu_util.a" "$BLD/lib/librelion_lib.a" \
  /usr/lib/x86_64-linux-gnu/libfftw3f.so /usr/lib/x86_64-linux-gnu/libfftw3.so \
  /opt/cuda/current/lib64/libcudart.so /opt/cuda/current/lib64/libcufft.so /opt/cuda/current/lib64/libcurand.so \
  -ltiff -lpng -ljpeg -lrt -lpthread -ldl
shift
exec "$BIN" "$CAPTURE_DIR"
