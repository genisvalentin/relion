#!/bin/bash
if [ "${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t nvtx -s none --cpuctxsw=none --gpuctxsw=true  -o /opt/relion-opt-tools/testbed/runs/H7/s8/ctxsw8/prof_r1 -f true "$@"
else
  exec "$@"
fi
