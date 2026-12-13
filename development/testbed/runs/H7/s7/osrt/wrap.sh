#!/bin/bash
if [ "${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda,nvtx,osrt -s none --cpuctxsw=none -o /opt/relion-opt-tools/testbed/runs/H7/s7/osrt/prof_r1 -f true "$@"
else
  exec "$@"
fi
