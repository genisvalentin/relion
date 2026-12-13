#!/bin/bash
# summarize sweep outputs matching a glob: sumsweep.sh 'G3_K1_i1_c3*'
cd /opt/relion-opt-tools/testbed/runs/K1/sweep
for f in $(ls -tr $1.sqlite 2>/dev/null); do b=${f%.sqlite}
 echo "$b $(grep -o 'EXIT_CODE.*' $b.log) $(python3 ../d2c_nsys.py $f 200 | grep -E 'tiled_kernel|pipe_kernel|v3_kernel|cuda_kernel_diff2_coarse' | awk '{for(i=1;i<=NF;i++){ if($i ~ /ms\/part/) printf "%s ms/p ", $(i-1); if($i=="regs"||$i=="smem"||$i=="blk") printf "%s=%s ", $i, $(i+1)}}')"
done
