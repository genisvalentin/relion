#!/bin/bash
# K1 final measurements: nsys per regime, then interleaved timing (INT / K1 IMPL=1 / K1 IMPL=0) x3 after a warm-up
TB=/opt/relion-opt-tools/testbed
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH TMPDIR=$TB/tmp
F=$TB/runs/K1/final; mkdir -p $F; cd $TB
run() { # tag build impl regime [nsys]
  local tag=$1 b=$2 impl=$3 R=$4 O=$F/$1
  if [ "$5" = nsys ]; then
    RELION_D2C_IMPL=$impl RELION_BIN=$TB/builds/$b-bench/bin OUTDIR=$O NTHREADS=8 ./gpu_lock.sh nsys profile -t cuda -o $O.prof -f true bash fixtures/regimes/$R.sh > $O.log 2>&1
    nsys export --type sqlite -o $O.sqlite -f true $O.prof.nsys-rep > /dev/null 2>&1; rm -f $O.prof.nsys-rep
    python3 $TB/runs/K1/d2c_nsys.py $O.sqlite 1000 >> $O.log
  else
    RELION_D2C_IMPL=$impl RELION_BIN=$TB/builds/$b-bench/bin OUTDIR=$O NTHREADS=8 ./gpu_lock.sh bash fixtures/regimes/$R.sh > $O.log 2>&1
  fi
  echo "$tag $(grep -o 'HOST_LOADAVG [0-9.]*' $O.log) $(grep -E '^expectation ' $O.log | head -1 | tr -s ' ') $(grep -E 'WALL_SECONDS|EXIT_CODE' $O.log | tr '\n' ' ')"
}
for R in G3 L5 G2 L4; do
  run nsys_INT_$R INT 0 $R nsys; run nsys_K1i0_$R K1 0 $R nsys; run nsys_K1i1_$R K1 1 $R nsys; run nsys_K1i2_$R K1 2 $R nsys
done
for R in G3 L5 G2 L4; do
  run warm_$R K1 1 $R
  for rep in 1 2 3; do
    run t_INT_${R}_r$rep INT 0 $R; run t_K1i1_${R}_r$rep K1 1 $R; run t_K1i0_${R}_r$rep K1 0 $R
  done
done
echo ALL_DONE
