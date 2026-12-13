#!/usr/bin/env bash
# I93 Phase 4 slice 1 (P1-BP8: active-pixel list, builds/I93b = I93a + P1) on U1 and FIX-BG-L3. Owner session only.
#  1. U1 multi-body: P93C (I86 table/group + I72 device-tail checks with the list on), P93X.1/P93X.2 (list off, repeat =
#     atomic-order floor), P93.1 (list on); maps kept; mapcmp/posecmp P93X.1 vs P93X.2 (floor) and P93.1.
#  2. L3 check arm C93P (I86 table check + group check, list on, MSTEP timers).
#  3. L3 timed ABBA x2: P93X.1 P93.1 P93.2 P93X.2 (maps kept until compared): l3cmp P93X.1 vs P93X.2 (floor), P93.1, P93.2.
#  4. Gates vs pinned baseline; table with paired differences vs P93X.
# Pre-registered (Issues/I93.md Phase 4 + stop rules): keep P1-BP8 if checks are clean, map rel-RMS of P93 vs P93X is
# within 3x the P93X repeat floor, no pose changes beyond the floor's count, strict FSC, and the mean L3 wall of P93 is
# lower than P93X by more than the larger of 0.2 s and the repeat spread; otherwise park with the measured ceiling.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m runs/I93/q2)
U=runs/I93/q2-u1
for d in "$D" "$U"; do [[ ! -e $d ]] || { echo "exists: $d"; exit 2; }; done
mkdir -p "$D"
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
(cd builds/I93b && sha256sum -c --quiet executables.sha256) || { hdr "I93b executables changed"; exit 1; }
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
  grep -h "I93_ACTPX" "$D/$name/run.log" | sort | uniq -c | head -4
}
hdr "1. U1 multi-body: checks, off x2, on (maps kept)"
wait_quiet
mkdir -p $U
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $U --points U1 --arms P93C.1,P93X.1,P93.1,P93X.2
python3 - <<'EOF'
import json, glob, sys
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/I93/q2-u1/*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab_check'), j.get('i86_wgrp_check'), j.get('i72_dev_check', [])[-1:])
ok = set(fs) == {'U1-P93C.1', 'U1-P93X.1', 'U1-P93.1', 'U1-P93X.2'} and not any(j.get('problems') for j in fs.values())
c = fs.get('U1-P93C.1', {})
ok = ok and bool(c.get('i86_tab_check')) and all(x[0] == 'ok' and x[1] > 0 and x[2] == 0 for x in c['i86_tab_check'])
ok = ok and bool(c.get('i86_wgrp_check')) and all(x[0] == 'ok' and x[2] > 0 and x[3] == 0 for x in c['i86_wgrp_check'])
print('I93_P1_U1', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
u1=$?
grep -h "I93_ACTPX" $U/U1-P93.1/run.log $U/U1-P93X.1/run.log 2>/dev/null | sort | uniq -c | head -6
python3 runs/I64/mapcmp.py $U/U1-P93X.1 $U/U1-P93X.2 $U/U1-P93.1 --json $U/mapcmp.json > $U/mapcmp.txt; echo rc_mapcmp=$?
grep -v it000 $U/mapcmp.txt | head -12
python3 runs/I64/posecmp.py $U/U1-P93X.1 $U/U1-P93X.2 $U/U1-P93.1 > $U/posecmp.txt 2>&1; echo rc_posecmp=$?
head -12 $U/posecmp.txt
python3 tools/clean_runs.py --apply $U > /dev/null
[[ $u1 == 0 ]] || { hdr "U1 FAILED - L3 skipped"; exit 1; }
hdr "2. L3 check arm"
arm C93P I93b RELION_I86_TAB=2 RELION_I86_WGRP_CHECK=1 RELION_MSTEP_TIMERS=1
grep -q '"exit": "0"' "$D/C93P/summary.json" || { hdr "CHECK ARM FAILED"; exit 1; }
grep -h "I86_TAB_CHECK\|I86_WGRP_CHECK" "$D/C93P/run.log" | head -6
hdr "3. L3 timed ABBA"
arm P93X.1 I93b RELION_I93_ACTPX=0
arm P93.1 I93b
arm P93.2 I93b
arm P93X.2 I93b RELION_I93_ACTPX=0
python3 runs/I93/l3cmp.py "$D/P93X.1" "$D/P93X.2" "$D/P93.1" "$D/P93.2"; echo rc_l3cmp=$?
hdr "4. gates"
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 $D/P93X.1 $D/P93X.2 $D/P93.1 $D/P93.2 $D/C93P; echo rc_gate_pinned=$?
python3 runs/I93/table.py "$D" --ref P93X --json "$D/table.json"
python3 - "$D" <<'EOF'
import pathlib, sys
n = b = 0
for p in pathlib.Path(sys.argv[1]).rglob('*'):
    if p.is_file() and (p.suffix == '.mrc' or (p.name.endswith('_data.star') and not p.name.startswith(('run_it002', 'run_it003')))):
        b += p.stat().st_size; n += 1; p.unlink()
print(f'removed {n} files, {b / 1e9:.2f} GB')
EOF
hdr "QUEUE_I93_Q2_DONE"
