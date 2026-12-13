#!/usr/bin/env bash
# opt/int18 qualification (= opt/int17 + I86 slice-2 guard + slices 3 and 4). Owner session only.
#  1. Build builds/INT18 at the pinned SHA.
#  2. U1 smoke: N18C (table check + group check, both must report >0 comparisons and 0 mismatches) and N18 (default).
#  3. L3-MBRIB on the v2 restart: INT18, INT17 (same-session bracket for the increment), INT18.
#  4. Per-body POL-GATES vs the default control, vs today's session native (runs/INT17/native-r1) and vs the INT17 bracket.
# usage: queue.sh <full sha of opt/int18>
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
SHA=${1:?full sha}
[[ ${#SHA} == 40 ]] || { echo "need a full 40-char sha"; exit 2; }
for d in runs/INT18/smoke-r1 runs/INT18/l3-r1 runs/INT18/int17-r3 runs/INT18/l3-r2; do [[ ! -e $d ]] || { echo "exists: $d"; exit 2; }; done
hdr "INT18 build $SHA"
bash runs/INT18/build.sh $SHA INT18 > runs/INT18/build.out 2>&1; echo rc_build=$?
tail -3 runs/INT18/build.out
grep -q "INT18_BUILD_PASS $SHA" runs/INT18/build.out || { hdr "BUILD FAILED"; exit 1; }
hdr "U1 smoke"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/INT18/smoke-r1 --points U1 --arms N18C.1,N18.1
python3 - <<'EOF'
import json, glob, sys
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/INT18/smoke-r1/*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab_check'), j.get('i86_wgrp_check'))
ok = set(fs) == {'U1-N18C.1', 'U1-N18.1'} and not any(j.get('problems') for j in fs.values())
c = fs.get('U1-N18C.1', {})
ok = ok and bool(c.get('i86_tab_check')) and all(x[0] == 'ok' and x[1] > 0 and x[2] == 0 for x in c['i86_tab_check'])
ok = ok and bool(c.get('i86_wgrp_check')) and all(x[0] == 'ok' and x[2] > 0 and x[3] == 0 for x in c['i86_wgrp_check'])
print('INT18_SMOKE', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
[[ $? == 0 ]] || { hdr "SMOKE FAILED"; exit 1; }
python3 tools/clean_runs.py --apply runs/INT18/smoke-r1
hdr "L3-MBRIB INT18 r1"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT18/l3-r1 --build INT18; echo rc_l3_r1=$?
hdr "L3-MBRIB INT17 (same-session bracket)"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT18/int17-r3 --build INT17; echo rc_int17=$?
hdr "L3-MBRIB INT18 r2"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT18/l3-r2 --build INT18; echo rc_l3_r2=$?
python3 runs/I62/gate_mb.py runs/INT18/l3-r1 runs/INT18/l3-r2 runs/INT18/int17-r3 --json runs/INT18/gates.json
python3 runs/I62/gate_mb.py --control runs/INT17/native-r1 runs/INT18/l3-r1 runs/INT18/l3-r2 --json runs/INT18/gates-vs-session-native.json
python3 runs/I62/gate_mb.py --control runs/INT18/int17-r3 runs/INT18/l3-r1 runs/INT18/l3-r2 --json runs/INT18/gates-vs-int17.json
hdr "QUEUE_INT18_DONE"
