#!/bin/bash
# Interleaved timing: INT-bench vs K2-bench (tiled, default) vs K2-bench with RELION_*_IMPL=orig
T=/opt/relion-opt-tools/testbed
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH TMPDIR=$T/tmp
TAG=${TAG:-timing}; REPS=${REPS:-5}; REGIMES=${REGIMES:-"L5 L4 G3"}
cd $T
for R in $REGIMES; do
 for i in $(seq 1 $REPS); do
  for cfg in int k2 k2orig; do
   case $cfg in
    int) B=INT-bench; E="";;
    k2) B=K2-bench; E="";;
    k2orig) B=K2-bench; E="RELION_BP_IMPL=orig RELION_WAVG_IMPL=orig";;
   esac
   O=$T/runs/K2/$TAG/$R/${cfg}_r$i
   mkdir -p $O
   env $E RELION_BIN=$T/builds/$B/bin OUTDIR=$O NTHREADS=8 ./gpu_lock.sh bash fixtures/regimes/$R.sh > $O.log 2>&1
   echo "$R $cfg $i $(grep HOST_LOADAVG $O.log | awk '{print $2}') $(grep '^expectation ' $O.log | awk '{print $3}') $(grep '^maximization' $O.log | awk '{print $3}') $(grep WALL_SECONDS $O.log | awk '{print $2}') $(grep EXIT_CODE $O.log | awk '{print $2}')" | tee -a $T/runs/K2/$TAG/results.txt
  done
 done
done
