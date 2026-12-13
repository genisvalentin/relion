#!/usr/bin/env bash
# I86-S2b: build builds/I86c (wp/I86-shift-tables @ 29599695 = S2 + BP8 table loads four pairs ahead), U1 check mode,
# then J14 interleaved: S2B (I86c), S2 (I86b), S20 (I86b, tables off), S2B. Launch from the testbed root.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
hdr "I86c build"
bash runs/I86/build_s2.sh 29599695719e2d3a62e95bc21b91278e47e2e7a8 I86c > runs/I86/build_s2b.out 2>&1; echo rc_build=$?
tail -3 runs/I86/build_s2b.out
grep -q I86B_BUILD_PASS runs/I86/build_s2b.out || { hdr "BUILD FAILED"; exit 1; }
D=runs/I86/s2b-r1
hdr "U1 check mode"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms S2BC.1
hdr "J14 interleaved"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J14 --arms S2B.1,S2.1,S20.1,S2B.2
python3 - <<'EOF'
import json, glob
for f in sorted(glob.glob('runs/I86/s2b-r1/*/exit.json')):
    j = json.load(open(f)); print(f.split('/')[-2], round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab'), j.get('i86_tab_check'))
EOF
python3 tools/clean_runs.py --apply $D
hdr "I86_S2B_DONE"
