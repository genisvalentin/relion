#!/usr/bin/env bash
# I93 Phase 3 (V1: row-packed symmetrise / reconstruct transfers, builds/I93c = I93 S1/S2 + V1; P1-BP8 reverted).
# Owner session only.
#  1. U1 multi-body (shares the reconstruct path): V93C (RELION_I93_VOLPACK=2 bitwise check + I86/I72 checks),
#     V93X.1 (stock transfers), V93.1 (packed); maps kept; mapcmp/posecmp V93X.1 vs V93.1 (bitwise-class expectation:
#     only the run-to-run atomic floor, so the U1 S6 repeat floors apply).
#  2. L3 check arm C93V (VOLPACK=2, MSTEP timers): I93_VOLPACK checks > 0 and 0 mismatching on every rank.
#  3. L3 timer pair T93VX / T93V (MSTEP timers): the targeted buckets (applyPointGroupSymmetry (GPU), i49 H2D).
#  4. L3 timed ABBA: V93X.1 V93.1 V93.2 V93X.2 (maps kept until l3cmp), gates, table vs V93X.
# Pre-registered (Issues/I93.md Phase 3 + stop rules): keep V1 if every check is clean and either the paired L3 wall
# difference exceeds the repeat spread or the targeted buckets gain >= 0.2 s per rank; otherwise park it.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m runs/I93/q4)
U=runs/I93/q4-u1
for d in "$D" "$U"; do [[ ! -e $d ]] || { echo "exists: $d"; exit 2; }; done
mkdir -p "$D"
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
(cd builds/I93c && sha256sum -c --quiet executables.sha256) || { hdr "I93c executables changed"; exit 1; }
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
  grep -h "I93_VOLPACK" "$D/$name/run.log" | sed 's/rank=[0-9]* //' | sort | uniq -c | head -6
}
hdr "1. U1 multi-body: check, off, on (maps kept)"
wait_quiet
mkdir -p $U
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $U --points U1 --arms V93C.1,V93X.1,V93.1
python3 - <<'EOF'
import json, glob, sys, re
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/I93/q4-u1/*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab_check'), j.get('i86_wgrp_check'), j.get('i72_dev_check', [])[-1:])
ok = set(fs) == {'U1-V93C.1', 'U1-V93X.1', 'U1-V93.1'} and not any(j.get('problems') for j in fs.values())
c = fs.get('U1-V93C.1', {})
ok = ok and bool(c.get('i86_tab_check')) and all(x[0] == 'ok' and x[1] > 0 and x[2] == 0 for x in c['i86_tab_check'])
log = open('runs/I93/q4-u1/U1-V93C.1/run.log', errors='replace').read()
vp = re.findall(r'I93_VOLPACK rank=(\d+) mode=2 symmetrise_calls=(\d+) reconstruct_calls=(\d+) .* checks=(\d+) mismatching=(\d+)', log)
print('U1 volpack check lines:', vp)
ok = ok and len(vp) >= 2 and all(int(v[3]) > 0 and int(v[4]) == 0 for v in vp) and 'MISMATCH' not in log
print('I93_V1_U1', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
u1=$?
grep -h "I93_VOLPACK" $U/U1-V93.1/run.log | sed 's/rank=[0-9]* //' | sort | uniq -c | head -4
python3 runs/I64/mapcmp.py $U/U1-V93X.1 $U/U1-V93.1 --json $U/mapcmp.json > $U/mapcmp.txt; echo rc_mapcmp=$?
grep -v it000 $U/mapcmp.txt | head -14
python3 runs/I64/posecmp.py $U/U1-V93X.1 $U/U1-V93.1 > $U/posecmp.txt 2>&1; echo rc_posecmp=$?
head -6 $U/posecmp.txt
python3 tools/clean_runs.py --apply $U > /dev/null
[[ $u1 == 0 ]] || { hdr "U1 FAILED - L3 skipped"; exit 1; }
hdr "2. L3 check arm"
arm C93V I93c RELION_I93_VOLPACK=2 RELION_MSTEP_TIMERS=1
grep -h "I93_VOLPACK" "$D/C93V/run.log" | head -6
python3 - "$D/C93V/run.log" <<'EOF'
import re, sys
log = open(sys.argv[1], errors='replace').read()
vp = re.findall(r'I93_VOLPACK rank=(\d+) mode=2 symmetrise_calls=(\d+) reconstruct_calls=(\d+) .* checks=(\d+) mismatching=(\d+)', log)
ok = len(vp) >= 2 and all(int(v[1]) > 0 and int(v[3]) > 0 and int(v[4]) == 0 for v in vp) and 'MISMATCH' not in log and 'EXIT_CODE 0' in log
print('I93_V1_L3_CHECK', 'PASS' if ok else 'FAIL', vp)
sys.exit(0 if ok else 1)
EOF
[[ $? == 0 ]] || { hdr "CHECK ARM FAILED"; exit 1; }
hdr "3. L3 timer pair"
arm T93VX I93c RELION_I93_VOLPACK=0 RELION_MSTEP_TIMERS=1
arm T93V I93c RELION_MSTEP_TIMERS=1
for a in T93VX T93V; do echo "-- $a"; grep -E "rank=[12] (BP: applyPointGroupSymmetry \(GPU\)|i49: H2D|BP: reconstruct \(total\)|it: maximization\(\)|it: symmetriseReconstructions)" $D/$a/mstep.txt; done
hdr "4. L3 timed ABBA"
arm V93X.1 I93c RELION_I93_VOLPACK=0
arm V93.1 I93c
arm V93.2 I93c
arm V93X.2 I93c RELION_I93_VOLPACK=0
python3 runs/I93/l3cmp.py "$D/V93X.1" "$D/V93X.2" "$D/V93.1" "$D/V93.2"; echo rc_l3cmp=$?
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 $D/V93X.1 $D/V93X.2 $D/V93.1 $D/V93.2 $D/C93V; echo rc_gate_pinned=$?
python3 runs/I93/table.py "$D" --ref V93X --json "$D/table.json"
python3 - "$D" <<'EOF'
import pathlib, sys
n = b = 0
for p in pathlib.Path(sys.argv[1]).rglob('*'):
    if p.is_file() and (p.suffix == '.mrc' or (p.name.endswith('_data.star') and not p.name.startswith(('run_it002', 'run_it003')))):
        b += p.stat().st_size; n += 1; p.unlink()
print(f'removed {n} files, {b / 1e9:.2f} GB')
EOF
hdr "QUEUE_I93_Q4_DONE"
