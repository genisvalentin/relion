#!/bin/bash
# ncu on follower rank 1 only (24 launches of kernels matching 'backproject3D_bp8' after 1000); other ranks plain
if [ "${OMPI_COMM_WORLD_RANK:-0}" = "1" ]; then
  exec /opt/cuda/current/bin/ncu --target-processes all -k regex:'backproject3D_bp8' --launch-skip 1000 --launch-count 24 --set full -f -o /opt/relion-opt-tools/testbed/runs/I86/ncu-bp8-r1/J12-N18N.1/ncu/rep "$@"
else
  exec "$@"
fi
