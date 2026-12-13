#!/bin/bash
# usage: run1.sh <build:INT|K1> <regime> <outname> [nsys]   (env vars RELION_D2C_* passed through)
TB=/opt/relion-opt-tools/testbed
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH TMPDIR=$TB/tmp
B=$TB/builds/$1-bench/bin; R=$2; O=$TB/runs/K1/out/$3
mkdir -p $TB/runs/K1/out
cd $TB
if [ "$4" = nsys ]; then
  RELION_BIN=$B OUTDIR=$O NTHREADS=8 ./gpu_lock.sh nsys profile -t cuda -o $O.prof -f true bash fixtures/regimes/$R.sh > $O.log 2>&1
  nsys export --type sqlite -o $O.sqlite -f true $O.prof.nsys-rep > /dev/null 2>&1
  python3 $TB/runs/K1/d2c_nsys.py $O.sqlite >> $O.log
else
  RELION_BIN=$B OUTDIR=$O NTHREADS=8 ./gpu_lock.sh bash fixtures/regimes/$R.sh > $O.log 2>&1
fi
echo "$3: $(grep -E '^HOST_LOADAVG' $O.log | cut -c1-40) | $(grep -E '^expectation ' $O.log | head -1 | tr -s ' ') | $(grep WALL_SECONDS $O.log) $(grep EXIT_CODE $O.log)"
grep -E "D2C_CHECK|TOTAL d2c|diff2_coarse" $O.log | cut -c1-330
