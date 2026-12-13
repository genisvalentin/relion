#!/usr/bin/env bash
# Owner session: build builds/I93e (I93 head b1607906), then q5 (BP8 capture, P2 gate) and q6 (qualification).
set -u
cd /opt/relion-opt-tools/testbed
WT=I93 bash runs/INT21/build.sh b16079065ff5c5e1869c9323f0d8ad5b72346a6f I93e > runs/INT21/build-I93e.out 2>&1
tail -1 runs/INT21/build-I93e.out
grep -q "BUILD_PASS I93e" runs/INT21/build-I93e.out || { echo "BUILD FAILED"; exit 1; }
bash runs/I93/q5.sh > runs/I93/q5.out 2>&1; echo rc_q5=$?
bash runs/I93/q6.sh > runs/I93/q6.out 2>&1; echo rc_q6=$?
