#!/bin/bash
# usage: sweep.sh <regime> <build> "<IMPL>:<CFG>:<DBG>:<KSPLIT>" ...   (sub200, nsys, prints d2c ms/particle)
TB=/opt/relion-opt-tools/testbed
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH TMPDIR=$TB/tmp
R=$1; BLD=$2; shift 2
mkdir -p $TB/runs/K1/sweep; cd $TB
for spec in "$@"; do
  IFS=: read I C D K <<< "$spec"
  O=$TB/runs/K1/sweep/${R}_${BLD}_i${I}_c${C}_d${D}_k${K}
  RELION_D2C_IMPL=$I RELION_D2C_CFG=$C RELION_D2C_DBG=$D RELION_D2C_KSPLIT=$K SUBSET=sub200 RELION_BIN=$TB/builds/$BLD-bench/bin OUTDIR=$O NTHREADS=8 \
     ./gpu_lock.sh nsys profile -t cuda -o $O.prof -f true bash fixtures/regimes/$R.sh > $O.log 2>&1
  nsys export --type sqlite -o $O.sqlite -f true $O.prof.nsys-rep > /dev/null 2>&1
  echo "$R $BLD spec=$spec $(python3 $TB/runs/K1/d2c_nsys.py $O.sqlite 200 | grep -E 'tiled_kernel|cuda_kernel_diff2_coarse' | awk '{for(i=1;i<=NF;i++) if($i ~ /ms\/part/) printf "%s ", $(i-1); for(i=1;i<=NF;i++) if($i=="regs"||$i=="smem"||$i=="blk") printf "%s=%s ", $i, $(i+1)}') | $(python3 $TB/runs/K1/d2c_nsys.py $O.sqlite 200 | grep TOTAL | cut -d' ' -f5-7) $(grep EXIT_CODE $O.log)"
  rm -f $O.prof.nsys-rep
done
