#!/bin/bash
# run_regime.sh <regime> <build> <outdir> <nthreads>
# Runs one regime via gpu_lock.sh and echoes timing info.
# Usage: run_regime.sh L5 INT-bench /path/outdir 8
set -euo pipefail
REGIME="$1"
BUILD="$2"
OUTDIR="$3"
NTHREADS="${4:-8}"
cd /opt/relion-opt-tools/testbed
mkdir -p "$OUTDIR"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH TMPDIR=/opt/relion-opt-tools/testbed/tmp
RELION_BIN="/opt/relion-opt-tools/testbed/builds/$BUILD/bin" OUTDIR="$OUTDIR" NTHREADS="$NTHREADS" \
  ./gpu_lock.sh bash "fixtures/regimes/$REGIME.sh" > "$OUTDIR/run.log" 2> "$OUTDIR/run.err"
# Extract E-step time
grep -E "expectation\s*:" "$OUTDIR/run.log" | tail -1 || true
grep "HOST_LOADAVG" "$OUTDIR/run.err" | tail -1 || true
echo "REGIME=$REGIME BUILD=$BUILD NTHREADS=$NTHREADS OUTDIR=$OUTDIR"
