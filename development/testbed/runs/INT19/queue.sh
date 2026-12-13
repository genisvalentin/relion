#!/usr/bin/env bash
# opt/int19 qualification (= opt/int18 + I86 slice 6: BP8 per-thread translated column + packed pairs, default on) on
# FIX-RIB-MB6K v3 (FIX_RIB_VERSION default). Owner session only.
#  1. Build builds/INT19 at the pinned SHA.
#  2. U1 smoke: N19C (table, column and group checks: >0 comparisons, 0 mismatches) and N19 (default).
#  3. L3-MBRIB v3: INT19, INT18 (same-session bracket; INT18 has no v3 L3 yet), INT19.
#  4. Per-body POL-GATES vs the v3 native control (runs/I62/baseline-288-r3/native-a, V11-Ada) and vs the INT18 bracket.
# usage: queue.sh <full sha of opt/int19>
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
SHA=${1:?full sha}
[[ ${#SHA} == 40 ]] || { echo "need a full 40-char sha"; exit 2; }
for d in runs/INT19/smoke-r1 runs/INT19/l3-r1 runs/INT19/int18-v3 runs/INT19/l3-r2; do [[ ! -e $d ]] || { echo "exists: $d"; exit 2; }; done
if [[ -e builds/INT19 ]]; then
  # r1 of this queue built it and then stopped at a census output-directory whitelist (fixed); reuse after checks
  [[ $(cat builds/INT19/source.sha) == "$SHA" ]] && (cd builds/INT19 && sha256sum -c --quiet executables.sha256) || { hdr "EXISTING BUILD MISMATCH"; exit 1; }
  grep -q "INT19_BUILD_PASS $SHA" runs/INT19/build.out || { hdr "NO BUILD PASS RECORD"; exit 1; }
  hdr "INT19 build reused ($SHA)"
else
  hdr "INT19 build $SHA"
  bash runs/INT19/build.sh $SHA INT19 > runs/INT19/build.out 2>&1; echo rc_build=$?
  tail -3 runs/INT19/build.out
  grep -q "INT19_BUILD_PASS $SHA" runs/INT19/build.out || { hdr "BUILD FAILED"; exit 1; }
fi
hdr "U1 smoke"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/INT19/smoke-r1 --points U1 --arms N19C.1,N19.1
python3 - <<'EOF'
import json, glob, sys
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/INT19/smoke-r1/*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab_check'), j.get('i86_wgrp_check'))
ok = set(fs) == {'U1-N19C.1', 'U1-N19.1'} and not any(j.get('problems') for j in fs.values())
c = fs.get('U1-N19C.1', {})
ok = ok and bool(c.get('i86_tab_check')) and all(x[0] == 'ok' and x[1] > 0 and x[2] == 0 for x in c['i86_tab_check'])
ok = ok and bool(c.get('i86_wgrp_check')) and all(x[0] == 'ok' and x[2] > 0 and x[3] == 0 for x in c['i86_wgrp_check'])
print('INT19_SMOKE', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
[[ $? == 0 ]] || { hdr "SMOKE FAILED"; exit 1; }
python3 tools/clean_runs.py --apply runs/INT19/smoke-r1
hdr "L3-MBRIB v3 INT19 r1"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT19/l3-r1 --build INT19; echo rc_l3_r1=$?
hdr "L3-MBRIB v3 INT18 (same-session bracket)"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT19/int18-v3 --build INT18; echo rc_int18=$?
hdr "L3-MBRIB v3 INT19 r2"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT19/l3-r2 --build INT19; echo rc_l3_r2=$?
python3 runs/I62/gate_mb.py runs/INT19/l3-r1 runs/INT19/l3-r2 runs/INT19/int18-v3 --json runs/INT19/gates.json
python3 runs/I62/gate_mb.py --control runs/INT19/int18-v3 runs/INT19/l3-r1 runs/INT19/l3-r2 --json runs/INT19/gates-vs-int18.json
hdr "QUEUE_INT19_DONE"
