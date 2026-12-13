#!/usr/bin/env bash
if [[ ${OMPI_COMM_WORLD_RANK:-} == 1 ]]; then
  exec /opt/cuda/current/bin/nsys profile -t "$TRACE_MODE" -s none --cpuctxsw=none -o "$TRACE_OUT" "$@"
fi
exec "$@"
