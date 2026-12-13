#!/usr/bin/env bash
# I93 Phase 6 + I92 integration: qualification of builds/I93e = opt/int21 (INT20 + v13, the I92 candidate) + I93 S1
# (start-up overlap) + S2 (deferred threaded pre-read) + S4 (leader-printed host list, no 1 s sleep) + V1 (row-packed
# volume transfers, default-on under POL-INTEGRATION); P1-BP8 is parked and reverted. Owner session only.
#  1. U1 multi-body smoke: F93C (V1 bitwise check + I86/I72 checks), F93 (default); host list printed by the leader.
#  2. L3 check arm C93F: every I93 check mode (PREREAD=2, INITOVL=2, VOLPACK=2) + I86 table/group + I82 fine-job checks.
#  3. L3 timer arm T93F (MSTEP timers): the start-up split with S4.
#  4. L3 timed, interleaved twice: V13 (release v13), N21 (opt/int21), F93X (I93e, all I93 switches off), F93 (default).
#  5. Gates vs the pinned baseline and same-session V13.1; table vs N21.
# Pre-registered (Issues/I93.md Phase 6, POL-GATES): every check clean, strict FSC on every arm, F93 faster than N21
# and F93X in both rounds; the ledger records the F93 mean only as a same-session figure next to v13.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m runs/I93/q6)
U=runs/I93/q6-u1
for d in "$D" "$U"; do [[ ! -e $d ]] || { echo "exists: $d"; exit 2; }; done
mkdir -p "$D"
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
for b in V13-Ada INT21 I93e; do (cd builds/$b && sha256sum -c --quiet executables.sha256) || { hdr "$b executables changed"; exit 1; }; done
python3 tools/clean_runs.py --min-free-gb 60 || exit 1
wait_quiet() {
  local n=0
  while pgrep -x cc1plus > /dev/null || pgrep -x cicc > /dev/null || pgrep -x ptxas > /dev/null || pgrep -f relion_motion_refine > /dev/null; do
    (( n++ % 30 == 0 )) && echo "  waiting for foreign CPU work to finish ($(date +%T))"
    sleep 10
  done
  [[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { hdr "NOT ON AC"; exit 3; }
}
arm() {  # NAME BUILD [ENV=VAL ...]
  local name=$1 b=$2; shift 2
  mkdir "$D/$name"
  wait_quiet
  local t0=$(date +%s.%N)
  flock $L env "$@" RELION_BIN=/opt/relion-opt-tools/testbed/builds/$b/bin OUTDIR="$D/$name" NTHREADS=8 \
    ./gpu_lock.sh bash fixtures/L3.sh > "$D/$name/run.log" 2>&1
  local t1=$(date +%s.%N)
  bash tools/postproc.sh "$D/$name" >> "$D/$name/run.log" 2>&1
  python3 runs/I93/summarise.py "$D/$name" "$t0" "$t1" "$b" "$*"
}
hdr "1. U1 multi-body smoke"
wait_quiet
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $U --points U1 --arms F93C.1,F93.1
python3 - <<'EOF'
import json, glob, sys, re
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/I93/q6-u1/*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab_check'), j.get('i86_wgrp_check'), j.get('i72_dev_check', [])[-1:])
ok = set(fs) == {'U1-F93C.1', 'U1-F93.1'} and not any(j.get('problems') for j in fs.values())
c = fs.get('U1-F93C.1', {})
ok = ok and bool(c.get('i86_tab_check')) and all(x[0] == 'ok' and x[1] > 0 and x[2] == 0 for x in c['i86_tab_check'])
log = open('runs/I93/q6-u1/U1-F93C.1/run.log', errors='replace').read()
vp = re.findall(r'I93_VOLPACK rank=(\d+) mode=2 .* checks=(\d+) mismatching=(\d+)', log)
ok = ok and len(vp) >= 2 and all(int(v[1]) > 0 and int(v[2]) == 0 for v in vp)
ok = ok and 'MISMATCH' not in log and 'I93: host list printed by the leader' in log and log.count('runs on host') >= 3
print('I93_F_U1', 'PASS' if ok else 'FAIL', vp)
sys.exit(0 if ok else 1)
EOF
u1=$?
grep -h "runs on host\|I93: host" $U/U1-F93.1/run.log | head -5
python3 tools/clean_runs.py --apply $U > /dev/null
[[ $u1 == 0 ]] || { hdr "U1 FAILED"; exit 1; }
hdr "2. L3 check arm"
arm C93F I93e RELION_I93_PREREAD=2 RELION_I93_INITOVL=2 RELION_I93_VOLPACK=2 RELION_I86_TAB=2 RELION_I86_WGRP_CHECK=1 RELION_I82_FINE_JOBS=2 RELION_MSTEP_TIMERS=1
python3 - "$D/C93F/run.log" <<'EOF'
import re, sys
log = open(sys.argv[1], errors='replace').read()
vp = re.findall(r'I93_VOLPACK rank=(\d+) mode=2 symmetrise_calls=(\d+) reconstruct_calls=(\d+) .* checks=(\d+) mismatching=(\d+)', log)
pr = re.findall(r'I93: rank (\d) pre-read (\d+) of \d+ images .*\(bytewise check ok\)', log)
ov = 'overlapped the initial reference low-pass with the noise estimation (bitwise check ok' in log
tab = re.findall(r'I86_TAB_CHECK ok comparisons (\d+) mismatches (\d+)', log)
ok = (len(vp) >= 2 and all(int(v[1]) > 0 and int(v[3]) > 0 and int(v[4]) == 0 for v in vp) and len(pr) == 3 and ov
      and 'I93: host list printed by the leader' in log
      and len(tab) == 2 and all(int(t[1]) == 0 for t in tab) and 'MISMATCH' not in log and 'EXIT_CODE 0' in log)
print('I93_F_L3_CHECK', 'PASS' if ok else 'FAIL', vp, pr, ov, tab)
sys.exit(0 if ok else 1)
EOF
[[ $? == 0 ]] || { hdr "CHECK ARM FAILED"; exit 1; }
hdr "3. L3 timer arm"
arm T93F I93e RELION_MSTEP_TIMERS=1
grep "rank=1 I: \|rank=1 run: " $D/T93F/mstep.txt
hdr "4. L3 timed, interleaved"
for r in 1 2; do
  arm V13.$r V13-Ada
  arm N21.$r INT21
  arm F93X.$r I93e RELION_I93_PREREAD=0 RELION_I93_INITOVL=0 RELION_I93_VOLPACK=0 RELION_I93_HOSTLIST=0
  arm F93.$r I93e
done
hdr "5. gates"
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 $D/V13.1 $D/V13.2 $D/N21.1 $D/N21.2 $D/F93X.1 $D/F93X.2 $D/F93.1 $D/F93.2 $D/C93F; echo rc_gate_pinned=$?
python3 tools/fsc_metrics.py --gate $D/V13.1 $D/V13.2 $D/N21.1 $D/N21.2 $D/F93X.1 $D/F93X.2 $D/F93.1 $D/F93.2; echo rc_gate_v13=$?
python3 runs/I93/table.py "$D" --ref N21 --json "$D/table.json"
python3 runs/I93/table.py "$D" --ref F93X | tail -3
python3 - "$D" <<'EOF'
import pathlib, sys
n = b = 0
for p in pathlib.Path(sys.argv[1]).rglob('*'):
    if p.is_file() and (p.suffix == '.mrc' or (p.name.endswith('_data.star') and not p.name.startswith(('run_it002', 'run_it003')))):
        b += p.stat().st_size; n += 1; p.unlink()
print(f'removed {n} files, {b / 1e9:.2f} GB')
EOF
hdr "QUEUE_I93_Q6_DONE"
