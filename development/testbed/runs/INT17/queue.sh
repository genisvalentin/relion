#!/usr/bin/env bash
# opt/int17 qualification: build; U1 smoke (I86 check mode + default, census N17C/N17); L3-MBRIB on the v2 restart:
# INT17, native V11-Ada (session bracket), INT17; per-body POL-GATES vs the default control and vs the session native.
# Launch from the testbed root.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
SHA=77d41fe270cd0e7761b714ce0d171718714b2174
hdr "INT17 build"
bash runs/INT17/build.sh $SHA INT17 > runs/INT17/build.out 2>&1; echo rc_build=$?
tail -3 runs/INT17/build.out
grep -q "INT17_BUILD_PASS $SHA" runs/INT17/build.out || { hdr "BUILD FAILED"; exit 1; }
hdr "U1 smoke"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/INT17/smoke-r1 --points U1 --arms N17C.1,N17.1
python3 - <<'EOF'
import json, glob, sys
bad = 0
for f in sorted(glob.glob('runs/INT17/smoke-r1/*/exit.json')):
    j = json.load(open(f)); print(f.split('/')[-2], round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab'), j.get('i86_tab_check'))
    bad += bool(j.get('problems')) or any(c[2] != 0 for c in (j.get('i86_tab_check') or []))
sys.exit(1 if bad else 0)
EOF
[[ $? == 0 ]] || { hdr "SMOKE FAILED"; exit 1; }
python3 tools/clean_runs.py --apply runs/INT17/smoke-r1
hdr "L3-MBRIB INT17 r1"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT17/l3-r1 --build INT17; echo rc_l3_r1=$?
hdr "L3-MBRIB native V11-Ada (session bracket)"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT17/native-r1 --build V11-Ada; echo rc_native=$?
hdr "L3-MBRIB INT17 r2"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT17/l3-r2 --build INT17; echo rc_l3_r2=$?
python3 runs/I62/gate_mb.py runs/INT17/l3-r1 runs/INT17/l3-r2 runs/INT17/native-r1 --json runs/INT17/gates.json
python3 runs/I62/gate_mb.py --control runs/INT17/native-r1 runs/INT17/l3-r1 runs/INT17/l3-r2 --json runs/INT17/gates-vs-session-native.json
hdr "QUEUE_INT17_DONE"
