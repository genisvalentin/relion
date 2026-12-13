#!/bin/bash
# ncu on follower rank 1 only (60 launches of kernels matching 'wavg_tiled|backproject3D_bp8|diff2_fine' after 3000); other ranks plain
if [ "${OMPI_COMM_WORLD_RANK:-0}" = "1" ]; then
  exec /opt/cuda/current/bin/ncu --target-processes all -k regex:'wavg_tiled|backproject3D_bp8|diff2_fine' --launch-skip 3000 --launch-count 60 --set full -f -o /opt/relion-opt-tools/testbed/runs/I86/ncu-r1/J14-QN/ncu/rep "$@"
else
  exec "$@"
fi
