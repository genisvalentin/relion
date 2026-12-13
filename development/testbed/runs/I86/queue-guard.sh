#!/usr/bin/env bash
# Build the I86-S2 guard (a9e71d1c) and run the shared-memory defect reproduction. Owner session only (OWNER.md).
set -u
cd /opt/relion-opt-tools/testbed
echo "== I86f build $(date +%H:%M:%S)"
bash runs/I86/build_guard.sh a9e71d1c93103a65d480a9fa74710de846453e34 I86f > runs/I86/build_guard.out 2>&1; echo rc_build=$?
tail -3 runs/I86/build_guard.out
grep -q I86F_BUILD_PASS runs/I86/build_guard.out || { echo BUILD FAILED; exit 1; }
bash runs/I86/tabguard.sh runs/I86/tabguard-r1
echo "== QUEUE_GUARD_DONE $(date +%H:%M:%S)"
