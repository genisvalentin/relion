#!/bin/bash
if [ "${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda -s none --cpuctxsw=none -o /opt/relion-opt-tools/testbed/runs/H7/s8/trace8/prof_r1 -f true "$@"
else
  exec "$@"
fi
