#!/usr/bin/env bash
# I90 S0b (controls for S0: scorer box and seed spread): runs runs/I90/s0b.py under
# the bench and GPU locks (subtraction is CPU-heavy, so it must not overlap timed runs). Owner session only.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
# (the slice-5 queue has finished; 7 subtraction ranks ran out of host memory on 2026-12-09, so 3 ranks)
hdr "I90 S0b start"
python3 tools/clean_runs.py --min-free-gb 60 > /dev/null
# r6 (00:45): all arms with RELION_D2C_TEX2=0 (I91: the K1 projector copy doubles projector memory; r5 288s90/288s91 again out of GPU memory in the final iteration, then segfault 139 in teardown). r5 (00:14) n3 after host programs closed. r4 (00:04): non-MPI refuses split halves; r5 = n3 again after the user closed other programs. r3 (23:52): -n 2 rejected (split halves need 3 MPI ranks); r4 runs non-MPI relion_refine. r2 (22:52): 288s90 and 288s91 OOM again (n3); r3 uses one follower. r1 (2026-12-09 22:45) died in 288s90 final iteration: CudaCustomAllocator out of memory (fragmentation; S0 288a/b passed), log s0b-r1-oom-run.log
free -m | head -2
# device memory every 5 s while S0b runs (diagnosis of the 288 final-iteration OOM)
nvidia-smi --query-gpu=timestamp,memory.used,memory.total --format=csv,noheader -l 5 > runs/I90/s0b-r6-gpumem.csv 2>&1 &
MON=$!
export I90_RELION_ENV=RELION_D2C_TEX2=0
flock /tmp/relion-opt-build-or-bench.lock ./gpu_lock.sh python3 -u runs/I90/s0b.py runs/I90/s0b-r6
kill $MON 2>/dev/null
echo rc_s0b=$?
du -sh runs/I90/s0b-r6
hdr "I90_S0B_QUEUE_DONE"
