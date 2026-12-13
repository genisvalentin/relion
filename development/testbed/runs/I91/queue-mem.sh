#!/usr/bin/env bash
# I91 acceptance: 288 px S0b arm (288s90) on two GPU followers with the K1-only build and no RELION_* settings.
# Device memory every 5 s to runs/I91/mem288-<run>-gpumem.csv. usage: queue-mem.sh RUN BUILD
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset I90_RELION_ENV CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
R=${1:?run name}; B=${2:?build}
python3 tools/clean_runs.py --min-free-gb 60 > /dev/null
free -m | head -2
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
nvidia-smi --query-gpu=timestamp,memory.used,memory.total --format=csv,noheader -l 5 > runs/I91/$R-gpumem.csv 2>&1 &
MON=$!
./gpu_lock.sh python3 -u runs/I91/mem288.py runs/I91/$R $B; rc=$?
kill $MON 2>/dev/null
echo rc_mem288=$rc
python3 - runs/I91/$R-gpumem.csv <<'EOF'
import sys
v = [int(l.split(',')[1].split()[0]) for l in open(sys.argv[1]) if l.count(',') == 2 and 'MiB' in l]
print('I91_GPUMEM samples', len(v), 'peak MiB', max(v) if v else None)
EOF
du -sh runs/I91/$R
echo "== I91_MEM_DONE $(date +%T)"
