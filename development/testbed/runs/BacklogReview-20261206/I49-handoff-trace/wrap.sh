#!/bin/bash
if [ "${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda,nvtx -s none --cpuctxsw=none -o /opt/relion-opt-tools/testbed/runs/BacklogReview-20261206/I49-handoff-trace/prof_r1 -f true "$@"
else
  exec "$@"
fi
