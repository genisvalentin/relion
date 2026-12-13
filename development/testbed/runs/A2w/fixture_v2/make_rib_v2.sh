#!/bin/bash
# Fixture v2 (2026-12-02): drive run_auto.sh and stop the native RIB-30K auto-refine as soon as
# iteration 1 is fully written (adaptation of runs/D5/regen_to_it003.sh, which stops at it003;
# RELION 5.1 auto-refine ignores --iter, so the stop is external).
set -u
T=/opt/relion-opt-tools/testbed
R=$T/runs/A2w/fixture_v2/rib_trunk
LOG=$R/run.log
rm -rf "$R/run" "$R/tmp"; mkdir -p "$R/run" "$R/tmp"
: > "$LOG"
setsid bash "$T/runs/A2w/fixture_v2/run_auto.sh" >> "$LOG" 2>&1 &
pid=$!
echo "[$(date -u +%FT%TZ)] rib started pid=$pid"
ok=0
for i in $(seq 1 600); do
  if [[ -f $R/run/run_it001_optimiser.star && -s $R/run/run_it001_half1_class001.mrc ]]; then ok=1; break; fi
  if ! kill -0 $pid 2>/dev/null; then echo "runner exited before it001"; break; fi
  sleep 3
done
if [[ $ok == 1 ]]; then
  echo "[$(date -u +%FT%TZ)] it001 written; size=$(stat -c%s $R/run/run_it001_half1_class001.mrc) -> stopping"
  kill -TERM -- -$pid 2>/dev/null
  for i in $(seq 1 20); do kill -0 $pid 2>/dev/null || break; sleep 1; done
  kill -KILL -- -$pid 2>/dev/null
  pkill -f "relion_refine_mpi.*fixture_v2/rib_trunk" 2>/dev/null
  pkill -f "prterun.*fixture_v2/rib_trunk" 2>/dev/null
  sleep 3
  echo "[$(date -u +%FT%TZ)] stopped; it001 maps: $(ls $R/run/run_it001_half?_class001.mrc 2>/dev/null | wc -l)"
else
  echo "[$(date -u +%FT%TZ)] FAILED to reach it001"
fi
grep -a "EXIT_CODE\|WALL_SECONDS" "$LOG" | tail -3
