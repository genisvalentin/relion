#!/bin/bash
# Run the census on the L2 dumps now; pause it (SIGSTOP) during the timed BG L3 window of seq_a8.sh.
cd /opt/relion-opt-tools/testbed/runs/A8
F=seq_a8.out
nice -n 19 python3 census.py census RE2 G3 RG3 > census_l2.md 2>&1 &
P=$!
( while ! grep -q "== 4 BG L3" $F; do kill -0 $P 2>/dev/null || exit 0; sleep 3; done; kill -STOP $P; echo "$(date +%T) STOP"
  while ! grep -q "gate vs session" $F; do sleep 3; done; kill -CONT $P; echo "$(date +%T) CONT" ) > census_pause.log 2>&1 &
wait $P
echo "census rc=$?"
