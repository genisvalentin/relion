#!/bin/bash
if [ "${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda,nvtx -s none --cpuctxsw=none --gpu-metrics-devices=0 --gpu-metrics-frequency=20000 -o /opt/relion-opt-tools/testbed/runs/H8S2/census_gm/prof_r1 -f true "$@"
else
  exec "$@"
fi
