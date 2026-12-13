#!/usr/bin/env bash
# I93-P1 coarse + wavg (builds/I93f = opt/int22 + active-pixel lists for the tiled coarse diff2 and the tiled/grouped
# wavg) and the same-session native control (builds/NAT-master = pristine upstream master c8a33f56, user direction
# 2026-12-10: the 601 s fixture is the latest upstream; pinned layout n3/j4). Owner session only.
#  1. U1 multi-body: G93C (both check modes + I86/I72 checks), G93X.1/G93X.2 (lists off: atomic-order floor), G93.1;
#     maps kept for mapcmp/posecmp.
#  2. L3 check arm C93G (RELION_I93_D2CACT=2 RELION_I93_WAVGACT=2 + I86 checks).
#  3. L3 timed: round 1 F93 (opt/int22) G93X G93; NAT (native master, j4); round 2 G93 G93X F93.
#  4. nsys census rank 1: K93G (lists on) and K93GX (off); whole-run kernel time by name.
#  5. Gates vs the pinned baseline and vs same-session NAT; tables.
# Pre-registered (Issues/I93.md Phase 4, stop rules, POL-INTEGRATION): keep the lists default-on if every check is
# clean (wavg: untouched_nonzero 0, consumed values equal up to atomic order; coarse: |d(diff2-min)| on significant
# scores at the split-K floor), U1 maps of G93 vs G93X within 3x the G93X repeat floor with no extra pose changes,
# strict FSC on every arm, and a measured kernel-time gain in the targeted kernels (K93G vs K93GX); the L3 wall
# difference G93 - G93X is reported with its spread.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m runs/I93/q10)
U=runs/I93/q10-u1
for d in "$D" "$U"; do [[ ! -e $d ]] || { echo "exists: $d"; exit 2; }; done
mkdir -p "$D"
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
for b in I93e I93f NAT-master; do (cd builds/$b && sha256sum -c --quiet executables.sha256) || { hdr "$b executables changed"; exit 1; }; done
python3 tools/clean_runs.py --min-free-gb 60 || exit 1
wait_quiet() {
  local n=0
  while pgrep -x cc1plus > /dev/null || pgrep -x cicc > /dev/null || pgrep -x ptxas > /dev/null || pgrep -f relion_motion_refine > /dev/null; do
    (( n++ % 30 == 0 )) && echo "  waiting for foreign CPU work to finish ($(date +%T))"
    sleep 10
  done
  [[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { hdr "NOT ON AC"; exit 3; }
}
arm() {  # NAME BUILD NTHREADS [ENV=VAL ...]; start-up timed inside the lock
  local name=$1 b=$2 nt=$3; shift 3
  mkdir "$D/$name"
  wait_quiet
  flock $L bash -c 'date +%s.%N > "$0/t0"; exec env "$@"' "$D/$name" "$@" RELION_BIN=/opt/relion-opt-tools/testbed/builds/$b/bin \
    OUTDIR="$D/$name" NTHREADS=$nt ./gpu_lock.sh bash fixtures/L3.sh > "$D/$name/run.log" 2>&1
  local t1=$(date +%s.%N)
  bash tools/postproc.sh "$D/$name" >> "$D/$name/run.log" 2>&1
  python3 runs/I93/summarise.py "$D/$name" "$(cat "$D/$name/t0")" "$t1" "$b" "$*"
  grep -h "I93_D2CACT\|I93_WAVGACT\|I93: coarse\|I93: weighted" "$D/$name/run.log" | sort | uniq -c | head -8
}
hdr "1. U1 multi-body: checks, off x2, on (maps kept)"
wait_quiet
mkdir -p $U
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $U --points U1 --arms G93C.1,G93X.1,G93.1,G93X.2
python3 - <<'EOF'
import json, glob, sys, re
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/I93/q10-u1/*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab_check'), j.get('i86_wgrp_check'), j.get('i72_dev_check', [])[-1:])
ok = set(fs) == {'U1-G93C.1', 'U1-G93X.1', 'U1-G93.1', 'U1-G93X.2'} and not any(j.get('problems') for j in fs.values())
c = fs.get('U1-G93C.1', {})
ok = ok and bool(c.get('i86_tab_check')) and all(x[0] == 'ok' and x[1] > 0 and x[2] == 0 for x in c['i86_tab_check'])
log = open('runs/I93/q10-u1/U1-G93C.1/run.log', errors='replace').read()
dc = re.findall(r'I93_D2CACT_CHECK calls=(\d+) values=(\d+) max_abs\(d2-min \| d2-min<30\)=(\S+) max_abs\(d2-min\)=(\S+) max_rel=(\S+)', log)
wc = re.findall(r'I93_WAVGACT_CHECK calls=(\d+) consumed_values=(\d+) bitwise_equal=(\d+) max_rel=(\S+) untouched_nonzero=(\d+)', log)
print('D2CACT_CHECK', dc); print('WAVGACT_CHECK', wc)
ok = ok and len(dc) >= 2 and len(wc) >= 2 and all(int(w[4]) == 0 and int(w[0]) > 0 for w in wc) and all(int(d[0]) > 0 for d in dc)
print('I93_P1CW_U1', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
u1=$?
grep -h "I93_D2CACT\|I93_WAVGACT" $U/U1-G93.1/run.log $U/U1-G93X.1/run.log 2>/dev/null | sort | uniq -c | head -8
python3 runs/I64/mapcmp.py $U/U1-G93X.1 $U/U1-G93X.2 $U/U1-G93.1 --json $U/mapcmp.json > $U/mapcmp.txt; echo rc_mapcmp=$?
grep -v it000 $U/mapcmp.txt | head -14
python3 runs/I64/posecmp.py $U/U1-G93X.1 $U/U1-G93X.2 $U/U1-G93.1 > $U/posecmp.txt 2>&1; echo rc_posecmp=$?
head -12 $U/posecmp.txt
python3 tools/clean_runs.py --apply $U > /dev/null
[[ $u1 == 0 ]] || { hdr "U1 FAILED - L3 skipped"; exit 1; }
hdr "2. L3 check arm"
arm C93G I93f 8 RELION_I93_D2CACT=2 RELION_I93_WAVGACT=2 RELION_I86_TAB=2 RELION_I86_WGRP_CHECK=1
grep -h "I86_TAB_CHECK\|I86_WGRP_CHECK\|_CHECK calls" "$D/C93G/run.log" | head -8
grep -q '"exit": "0"' "$D/C93G/summary.json" || { hdr "CHECK ARM FAILED"; exit 1; }
hdr "3. L3 timed"
arm F93.1 I93e 8
arm G93X.1 I93f 8 RELION_I93_D2CACT=0 RELION_I93_WAVGACT=0
arm G93.1 I93f 8
arm NAT.1 NAT-master 4
arm G93.2 I93f 8
arm G93X.2 I93f 8 RELION_I93_D2CACT=0 RELION_I93_WAVGACT=0
arm F93.2 I93e 8
hdr "4. census (rank 1, nsys)"
for a in K93G K93GX; do
  wait_quiet
  if [[ $a == K93GX ]]; then O=$D/$a B=I93f bash runs/H12/census.sh RELION_I93_D2CACT=0 RELION_I93_WAVGACT=0 > $D/$a.out 2>&1
  else O=$D/$a B=I93f bash runs/H12/census.sh > $D/$a.out 2>&1; fi
  head -2 $D/$a.out
  python3 runs/I93/ktime.py $D/$a/prof_r1.sqlite 8
  [[ $a == K93G ]] && python3 runs/I93/memcpy_census.py $D/$a/prof_r1.sqlite 4 | head -30
  rm -f $D/$a/prof_r1.sqlite
done
hdr "5. gates"
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 $D/NAT.1 $D/F93.1 $D/F93.2 $D/G93X.1 $D/G93X.2 $D/G93.1 $D/G93.2 $D/C93G; echo rc_gate_pinned=$?
python3 tools/fsc_metrics.py --gate $D/NAT.1 $D/F93.1 $D/F93.2 $D/G93X.1 $D/G93X.2 $D/G93.1 $D/G93.2; echo rc_gate_native=$?
python3 runs/I93/table.py "$D" --ref G93X --json "$D/table.json"
python3 runs/I93/table.py "$D" --ref F93 | tail -3
python3 - "$D" <<'EOF'
import pathlib, sys
n = b = 0
for p in pathlib.Path(sys.argv[1]).rglob('*'):
    if p.is_file() and (p.suffix == '.mrc' or (p.name.endswith('_data.star') and not p.name.startswith(('run_it002', 'run_it003')))):
        b += p.stat().st_size; n += 1; p.unlink()
print(f'removed {n} files, {b / 1e9:.2f} GB')
EOF
hdr "QUEUE_I93_Q10_DONE"
