#!/bin/bash
# ncu on follower rank 1 only (80 launches of kernels matching 'wavg_tiled|backproject3D_bp8|diff2_fine|i86_shift_table' after 3000); other ranks plain
if [ "${OMPI_COMM_WORLD_RANK:-0}" = "1" ]; then
  exec /opt/cuda/current/bin/ncu --target-processes all -k regex:'wavg_tiled|backproject3D_bp8|diff2_fine|i86_shift_table' --launch-skip 3000 --launch-count 80 --set full -f -o /opt/relion-opt-tools/testbed/runs/I86/ncu-s2-r1/J14-S2N.1/ncu/rep "$@"
else
  exec "$@"
fi
