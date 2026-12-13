#!/bin/bash
if [ "${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda -s process-tree --cpuctxsw=process-tree --backtrace=dwarf --sampling-frequency=2000 -o /opt/relion-opt-tools/testbed/runs/H7/s6/cpuprof/base/prof_r1 -f true "$@"
else
  exec "$@"
fi
