#!/usr/bin/env bash
# I90 S0 (stock-tool proxy for a per-body box): waits for the I86 slice-5 queue (pid 701487), then runs runs/I90/s0.py under
# the bench and GPU locks (subtraction is CPU-heavy, so it must not overlap timed runs). Owner session only.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
# (the slice-5 queue has finished; 7 subtraction ranks ran out of host memory on 2026-12-09, so 3 ranks)
hdr "I90 S0 start"
python3 tools/clean_runs.py --min-free-gb 60 > /dev/null
flock /tmp/relion-opt-build-or-bench.lock ./gpu_lock.sh python3 -u runs/I90/s0.py runs/I90/s0-r1 --np 3
echo rc_s0=$?
du -sh runs/I90/s0-r1
hdr "I90_S0_QUEUE_DONE"
