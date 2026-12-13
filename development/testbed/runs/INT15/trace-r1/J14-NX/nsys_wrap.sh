#!/bin/bash
# nsys on the followers only (ranks 1 and 2); the leader runs plain
if [ "${OMPI_COMM_WORLD_RANK:-0}" != "0" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda,nvtx -s none --cpuctxsw=none -o /opt/relion-opt-tools/testbed/runs/INT15/trace-r1/J14-NX/trace/prof_r${OMPI_COMM_WORLD_RANK} -f true "$@"
else
  exec "$@"
fi
