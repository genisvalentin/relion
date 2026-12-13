#!/usr/bin/env bash
# I86 slice 4 default group size (builds/I86e @ 39c303df): 8 vs 4. Owner session only.
#  1. U1: S4G8C (table check + grouped-vs-per-orientation bitwise check at WG=8), then S4G8 vs S40 with maps kept.
#  2. J14 interleaved: S4G8, S4, S4G8, S4.
# Pre-registered rule (I86): default 8 if S4G8 is exact and faster than S4 in both pairs, by >= 5 s on the mean; else 4.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I86/s4g8-r1
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
grep -q 39c303df31cf5b8b4ebfc91a809e351e08f0ee37 builds/I86e/source.sha || { echo "builds/I86e is not 39c303df"; exit 2; }
hdr "U1: WG=8 checks, then S4G8 vs S40 (maps kept)"
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms S4G8C.1,S4G8.1,S40.1
python3 - <<'EOF'
import json, glob, sys
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/I86/s4g8-r1/U1-*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab_check'), j.get('i86_wgrp_check'))
ok = set(fs) == {'U1-S4G8C.1', 'U1-S4G8.1', 'U1-S40.1'} and not any(j.get('problems') for j in fs.values())
ok = ok and bool(fs['U1-S4G8C.1'].get('i86_wgrp_check')) and all(c[3] == 0 and c[2] > 0 for c in fs['U1-S4G8C.1']['i86_wgrp_check'])
print('I86_S4G8_U1', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
u1=$?
python3 runs/I64/mapcmp.py $D/U1-S40.1 $D/U1-S4G8.1 --json $D/mapcmp_U1.json > $D/mapcmp_U1.txt; echo rc_m=$?
python3 runs/I64/posecmp.py $D/U1-S40.1 $D/U1-S4G8.1 > $D/posecmp_U1.txt 2>&1; echo rc_p=$?
grep -v it000 $D/mapcmp_U1.txt | head -12; head -8 $D/posecmp_U1.txt
python3 tools/clean_runs.py --apply $D
[[ $u1 == 0 ]] || { hdr "U1 FAILED - J14 skipped"; exit 1; }
hdr "J14 interleaved: S4G8, S4, S4G8, S4"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J14 --arms S4G8.1,S4.1,S4G8.2,S4.2
python3 - <<'EOF'
import json, glob
for f in sorted(glob.glob('runs/I86/s4g8-r1/J14-*/exit.json')):
    j = json.load(open(f)); print(f.split('/')[-2], round(j.get('wall_s', 0), 1), j.get('problems'))
EOF
python3 tools/clean_runs.py --apply $D
hdr "I86_S4G8_DONE"
