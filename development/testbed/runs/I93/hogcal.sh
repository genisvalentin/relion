#!/usr/bin/env bash
# Calibrate memhog size: with HOG + 4.5 GB stand-in for the RELION ranks, how much of the TRPV5 stack stays cached?
set -uo pipefail
cd /opt/relion-opt-tools/testbed
S=datasets/EMPIAR-10256/subset50k.mrcs
for H in ${@:-10}; do
  python3 -u runs/I93/memhog.py 4.5 > /tmp/hogA.log 2>&1 &
  a=$!
  python3 -u runs/I93/memhog.py "$H" > /tmp/hogB.log 2>&1 &
  b=$!
  for i in $(seq 120); do grep -q READY /tmp/hogA.log && grep -q READY /tmp/hogB.log && break; sleep 1; done
  python3 runs/I93/stackcache.py warm $S > /dev/null
  python3 runs/I93/stackcache.py warm $S > /dev/null
  sleep 5
  echo "HOG $H: $(python3 tools/mincore.py $S) cg_current=$(awk '{printf "%.1f", $1/1e9}' /sys/fs/cgroup/memory.current) swap=$(awk '/SwapFree/{print $2}' /proc/meminfo)kB_free"
  kill $a $b; wait $a $b 2>/dev/null
done
