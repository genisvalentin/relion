#!/bin/bash
# HA-only variant of regen_to_it003.sh: regenerate runs/D5/trunk_regen/ha it003 half maps (deleted by
# the D5 map cleanup) and stop the auto-refine as soon as iteration 3 is fully written.
set -u
T=/opt/relion-opt-tools/testbed; R=$T/runs/D5/trunk_regen
sp=ha
rm -rf "$R/$sp/run" "$R/$sp/tmp"
mkdir -p "$R/$sp/run" "$R/$sp/tmp"
setsid bash "$T/runs/D5/regen_trunks.sh" "$sp" > "$T/runs/D5/regen_${sp}_r3.out" 2>&1 &
pid=$!
echo "[$(date -u +%T)] $sp started pid=$pid"
for i in $(seq 1 240); do
  if [ -f "$R/$sp/run/run_it003_optimiser.star" ] \
     && [ -f "$R/$sp/run/run_it003_half1_class001.mrc" ] \
     && [ -f "$R/$sp/run/run_it003_half2_class001.mrc" ]; then
    sleep 20; break
  fi
  if ! kill -0 $pid 2>/dev/null; then echo "$sp script exited early"; break; fi
  sleep 5
done
kill -TERM -- -$pid 2>/dev/null
sleep 5
pkill -f "relion_refine_mpi.*trunk_regen/$sp" 2>/dev/null
pkill -f "prterun.*trunk_regen/$sp" 2>/dev/null
sleep 3
echo "[$(date -u +%T)] $sp stopped; it003 mrc: $(ls $R/$sp/run/run_it003_half?_class001.mrc 2>/dev/null | wc -l)"
echo DONE
