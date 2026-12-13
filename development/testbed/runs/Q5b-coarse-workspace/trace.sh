#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
R=$T/runs/Q5b-coarse-workspace
NSYS=/opt/cuda/current/bin/nsys
export LD_LIBRARY_PATH=/opt/cuda/current/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export NTHREADS=4 SUBSET=sub1000 TMPDIR=$T/tmp RELION_EXE=relion_refine
unset EXTRA_FLAGS LAUNCH RELION_D2C_IMPL RELION_D2C_CFG RELION_D2C_KSPLIT RELION_D2C_CHECK RELION_D2C_DBG RELION_ACC_SERIAL
export RELION_D2C_VERBOSE=1
export RELION_BIN=$T/builds/$1/bin
export OUTDIR=$R/trace/$2
if [[ "$1" == Q5b-coarse-workspace ]]; then grep -Fxq 'BUILD_EXIT=0' "$R/build.log"; fi
mkdir -p "$OUTDIR"
"$T/gpu_lock.sh" env RELION_Q5_COARSE_WORKSPACE="$3" "$NSYS" profile --trace=cuda --sample=none --cpuctxsw=none \
    --cuda-memory-usage=true --cuda-trace-all-apis=true -o "$OUTDIR/cuda" \
    bash "$T/fixtures/regimes/L5.sh" >"$OUTDIR/profile.log" 2>&1
"$NSYS" export --type=sqlite -o "$OUTDIR/cuda.sqlite" "$OUTDIR/cuda.nsys-rep" >"$OUTDIR/export.log" 2>&1
