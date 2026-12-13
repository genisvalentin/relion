#!/usr/bin/env bash
# opt/int20 qualification (= opt/int19 + I72 GPU other-body subtraction, G1 sum + G2 device tail, default on
# + I91 single K1 projector copy + I61 job-slot fix) on FIX-RIB-MB6K v3. Owner session only.
#  1. Build builds/INT20 at the pinned SHA.
#  2. U1 smoke: N20C (I86 table and group checks, I72 device-tail check), N20G (I72 G1 sum check), N20 (default):
#     every check >0 comparisons and within its bound, I72 engaged with no fallback, no problems.
#  3. L3-MBRIB v3: INT20, one run (L3 budget rule: one L3 per candidate).
#  4. Per-body POL-GATES vs the v3 native control and vs INT19 l3-r1.
# usage: queue.sh <full sha of opt/int20>
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
SHA=${1:?full sha}
[[ ${#SHA} == 40 ]] || { echo "need a full 40-char sha"; exit 2; }
for d in runs/INT20/smoke-r1 runs/INT20/l3-r1; do [[ ! -e $d ]] || { echo "exists: $d"; exit 2; }; done
if [[ -e builds/INT20 ]]; then
  [[ $(cat builds/INT20/source.sha) == "$SHA" ]] && (cd builds/INT20 && sha256sum -c --quiet executables.sha256) || { hdr "EXISTING BUILD MISMATCH"; exit 1; }
  hdr "INT20 build reused ($SHA)"
else
  hdr "INT20 build $SHA"
  bash runs/INT20/build.sh $SHA INT20 > runs/INT20/build.out 2>&1; echo rc_build=$?
  tail -3 runs/INT20/build.out
  grep -q "INT20_BUILD_PASS $SHA" runs/INT20/build.out || { hdr "BUILD FAILED"; exit 1; }
fi
hdr "U1 smoke"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/INT20/smoke-r1 --points U1 --arms N20C.1,N20G.1,N20.1
python3 - <<'EOF'
import json, glob, sys
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/INT20/smoke-r1/*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab_check'), j.get('i86_wgrp_check'),
          j.get('i72_gpu_sums'), j.get('i72_dev_tails'), j.get('i72_dev_check', [])[-1:], j.get('i72_gpu_check', [])[-1:])
ok = set(fs) == {'U1-N20C.1', 'U1-N20G.1', 'U1-N20.1'} and not any(j.get('problems') for j in fs.values())
c = fs.get('U1-N20C.1', {})
ok = ok and bool(c.get('i86_tab_check')) and all(x[0] == 'ok' and x[1] > 0 and x[2] == 0 for x in c['i86_tab_check'])
ok = ok and bool(c.get('i86_wgrp_check')) and all(x[0] == 'ok' and x[2] > 0 and x[3] == 0 for x in c['i86_wgrp_check'])
ok = ok and bool(c.get('i72_dev_check')) and all(float(x[1]) < 1e-9 for x in c['i72_dev_check'])
g = fs.get('U1-N20G.1', {})
ok = ok and bool(g.get('i72_gpu_check')) and all(float(x[1]) < 1e-6 and int(x[3]) == 0 for x in g['i72_gpu_check'])
print('INT20_SMOKE', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
[[ $? == 0 ]] || { hdr "SMOKE FAILED"; exit 1; }
python3 tools/clean_runs.py --apply runs/INT20/smoke-r1
hdr "L3-MBRIB v3 INT20 r1"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT20/l3-r1 --build INT20; echo rc_l3_r1=$?
python3 runs/I62/gate_mb.py runs/INT20/l3-r1 --json runs/INT20/gates.json
python3 runs/I62/gate_mb.py --control runs/INT19/l3-r1 runs/INT20/l3-r1 --json runs/INT20/gates-vs-int19.json
hdr "QUEUE_INT20_DONE"
