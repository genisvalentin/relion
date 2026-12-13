#!/bin/bash
# usage: prof_int.sh <build> <tag> <regime> [env...]
T=/opt/relion-opt-tools/testbed
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH TMPDIR=$T/tmp
B=$1; TAG=$2; R=$3
cd $T
RELION_BIN=$T/builds/$B/bin OUTDIR=$T/runs/K2/prof/${TAG}_$R NTHREADS=8 ./gpu_lock.sh nsys profile -t cuda -o $T/runs/K2/prof/${TAG}_$R -f true bash fixtures/regimes/$R.sh > runs/K2/prof/${TAG}_$R.log 2>&1
nsys export --type sqlite -f true -o runs/K2/prof/${TAG}_$R.sqlite runs/K2/prof/${TAG}_$R.nsys-rep >/dev/null 2>&1
rm -f runs/K2/prof/${TAG}_$R.nsys-rep
