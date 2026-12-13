#!/bin/bash
if [ "${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda,nvtx -s none --cpuctxsw=none -o /opt/relion-opt-tools/testbed/runs/H12/census_h14j16/prof_r1 -f true "$@"
else
  exec "$@"
fi
