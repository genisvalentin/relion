#!/bin/bash
if [ "${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t nvtx -s process-tree -b dwarf --cpuctxsw=process-tree  -o /opt/relion-opt-tools/testbed/runs/H7/s7/j8b/cpuprof/prof_r1 -f true "$@"
else
  exec "$@"
fi
