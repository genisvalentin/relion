#!/usr/bin/env bash
# Smoke test for stackcache.py and memmon.py (no GPU).
set -euo pipefail
cd /opt/relion-opt-tools/testbed
S=datasets/EMPIAR-10256/subset50k.mrcs
time python3 runs/I93/stackcache.py warm $S
python3 runs/I93/stackcache.py evict $S 0.33
sleep 12 &
p=$!
python3 runs/I93/memmon.py /tmp/mm.csv $p $S
head -4 /tmp/mm.csv | cut -c1-220
