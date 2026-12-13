#!/bin/bash
# Stop the I77 census screen after its U12 arms (J14 arms move to a later queue so that the I66 build can run
# between timed sessions). Polls queue-r1.out; kills census.py before it launches the first J14 arm.
PID=$1
OUT=/opt/relion-opt-tools/testbed/runs/I79/queue-r1.out
while kill -0 "$PID" 2>/dev/null; do
  if grep -q 'DONE /opt/relion-opt-tools/testbed/runs/I77/screen-r1/U12-P.2' "$OUT"; then
    kill -TERM "$PID"
    echo "stopped census.py $PID after U12-P.2 at $(date +%H:%M:%S)" >> "$OUT"
    break
  fi
  if grep -q 'START /opt/relion-opt-tools/testbed/runs/I77/screen-r1/J14' "$OUT"; then
    echo "WATCHER LATE: J14 already started" >> "$OUT"
    break
  fi
  sleep 1
done
