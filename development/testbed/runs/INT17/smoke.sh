#!/usr/bin/env bash
# opt/int17 U1 smoke (I86 table check mode + default), re-run after queue.sh: its smoke step never ran (census campaign
# allowlist lacked runs/INT17) and its pass check accepted zero results. Requires both runs and 0 mismatches.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
echo "== U1 smoke $(date +%H:%M:%S) free=$(df -BG --output=avail /opt | tail -1)"
flock /tmp/relion-opt-build-or-bench.lock ./gpu_lock.sh python3 -u runs/I63/census.py runs/INT17/smoke-r1 --points U1 --arms N17C.1,N17.1
python3 - <<'EOF'
import json, glob, sys
fs = sorted(glob.glob('runs/INT17/smoke-r1/*/exit.json'))
bad = len(fs) != 2
for f in fs:
    j = json.load(open(f)); print(f.split('/')[-2], round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab'), j.get('i86_tab_check'))
    bad |= bool(j.get('problems')) or any(c[2] != 0 for c in (j.get('i86_tab_check') or []))
    if 'N17C' in f: bad |= not j.get('i86_tab_check')
print('INT17_SMOKE', 'FAIL' if bad else 'PASS')
EOF
python3 tools/clean_runs.py --apply runs/INT17/smoke-r1
