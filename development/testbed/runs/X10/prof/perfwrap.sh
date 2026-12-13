#!/bin/bash
# per-rank perf wrapper: flat host profile, CLOCK_MONOTONIC (perf only accepts NMI-safe clocks) + realtime anchor
python3 -c "import time;print(time.time(), time.clock_gettime(time.CLOCK_MONOTONIC))" > "$PERF_OUT/anchor.${OMPI_COMM_WORLD_RANK}.txt"
exec /opt/relion-opt-tools/perf/bin/perf record -q -m 16 -F 999 -k mono -o "$PERF_OUT/perf.${OMPI_COMM_WORLD_RANK}.data" -- "$@"
