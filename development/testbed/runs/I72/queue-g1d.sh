#!/usr/bin/env bash
# I72-G1 diagnosis: build the mode-3 binary as builds/I72gd, one U1 run (per-body projection vs host), then S0b r6.
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
SHA=$(git -C src/wt/I72g rev-parse HEAD)
rm -rf builds/I72gd
bash runs/I72/build.sh "$SHA" I72gd || { echo "I72gd BUILD FAIL"; grep -E " error" builds/I72gd/build.log | head; exit 1; }
flock /tmp/relion-opt-build-or-bench.lock ./gpu_lock.sh python3 -u runs/I63/census.py runs/I72/g1-r1 --points U1 --arms G72D; echo rc_diag=$?
grep -h "I72_GPU_DEBUG\|I72_GPU_CHECK" runs/I72/g1-r1/U1-G72D/run.log | head -40
bash runs/I90/queue-s0b.sh > runs/I90/queue-s0b.out 2>&1; echo rc_s0b=$?
grep -vE "HOST_LOADAVG" runs/I90/queue-s0b.out | grep -E "START|DONE|FAILED|^==" | cut -c1-200
bash runs/I61/bisect.sh runs/I61/bisect-r1 > runs/I61/bisect-r1.out 2>&1; echo rc_i61=$?; grep -E "I61_ARM|DONE" runs/I61/bisect-r1.out
