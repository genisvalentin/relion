#!/usr/bin/env bash
# I64: capture back-projection calls at U1 (INT16, BP8 path, both followers) and replay them through BB7, BP8 and a
# double-precision reference (runs/I64/bp8cap/bp8_accum, built from 5897ed9d; BP.cuh identical to opt/int16), grouped by
# body via the orientation count: head (O >= 200), SSU body (40 <= O < 200), LSU (O < 40). Dumps deleted afterwards.
# Launch from the testbed root.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I64/cap-r1
hdr "capture at U1"
CAP_AT=100 CAP_N=900 CAP_STEP=5 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms OCAP.1
echo rc_cap=$?
ls $D/U1-OCAP.1/bp8dump | wc -l; du -sh $D/U1-OCAP.1/bp8dump
X=runs/I64/bp8cap/bp8_accum
hdr "replay: head body"
flock $L ./gpu_lock.sh python3 -u runs/I64/capreplay.py $D/U1-OCAP.1/bp8dump $X $D/replay_head --min-o 200 --accum 120 --single 40 --ny 1,7
hdr "replay: SSU body"
flock $L ./gpu_lock.sh python3 -u runs/I64/capreplay.py $D/U1-OCAP.1/bp8dump $X $D/replay_ssu --min-o 40 --max-o 200 --accum 200 --single 30 --ny 1,7
hdr "replay: LSU"
flock $L ./gpu_lock.sh python3 -u runs/I64/capreplay.py $D/U1-OCAP.1/bp8dump $X $D/replay_lsu --min-o 1 --max-o 40 --accum 300 --single 30 --ny 1
rm -rf $D/U1-OCAP.1/bp8dump
python3 tools/clean_runs.py --apply $D
hdr "I64_CAP_DONE"
