#!/bin/bash
# rank 1 under ncu (10 back-projection launches after 3000), other ranks plain
if [ "$OMPI_COMM_WORLD_RANK" = 1 ]; then
  exec /opt/cuda/current/bin/ncu --target-processes all -k regex:${NCU_K:-backproject3D_tiled} --launch-skip ${NCU_SKIP:-3000} --launch-count ${NCU_N:-10} --set full -f -o $NCU_OUT "$@"
else
  exec "$@"
fi
