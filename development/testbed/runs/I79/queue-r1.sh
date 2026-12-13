#!/bin/bash
# I79 + I77 GPU queue (one bench/GPU lock session). Launch from the testbed root:
#   flock -n /tmp/relion-opt-build-or-bench.lock ./gpu_lock.sh bash runs/I79/queue-r1.sh > runs/I79/queue-r1.out 2>&1
# 1. I79 proof on L2-MBSMOKE (U1 replay, V11-Ada): A = CUDA_DISABLE_PTX_JIT=1 with an empty CUDA_CACHE_PATH,
#    C = JIT enabled with that same cache (warms it), B = flag again with the now-warm cache.
# 2. I77 same-binary H10 screen, interleaved N,X,X,N (P = default turns, H = RELION_H10_TURNS=0) at U1, U12, J14,
#    then a traced pair at U1 (NT, HT).
# 3. I79 L3-MBRIB native timing control without the flag (replay288 --updates 45, scored per body).
set -u
T=/opt/relion-opt-tools/testbed
cd "$T"
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY
for v in $(env | grep -o '^RELION_[A-Z0-9_]*'); do unset "$v"; done
J=runs/I79/jit-r1
mkdir -p "$J/cudacache"
[ -z "$(ls -A "$J/cudacache")" ] || { echo "cache dir not empty"; exit 2; }
stamp() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }

stamp "I79 A flag+empty cache"
CUDA_CACHE_PATH=$T/$J/cudacache python3 -u runs/I62/replay288.py $J/A-flag-cold --updates 1 --disable-ptx-jit; echo "rc_A=$?"
du -sk "$J/cudacache" | sed 's/^/cache_after_A_kB /'
stamp "I79 C no flag (same cache)"
CUDA_CACHE_PATH=$T/$J/cudacache python3 -u runs/I62/replay288.py $J/C-jit --updates 1; echo "rc_C=$?"
du -sk "$J/cudacache" | sed 's/^/cache_after_C_kB /'
stamp "I79 B flag+warm cache"
CUDA_CACHE_PATH=$T/$J/cudacache python3 -u runs/I62/replay288.py $J/B-flag-warm --updates 1 --disable-ptx-jit; echo "rc_B=$?"

stamp "I77 screen U1,U12,J14 N,X,X,N"
python3 -u runs/I63/census.py runs/I77/screen-r1 --points U1,U12,J14 --arms P.1,H.1,H.2,P.2; echo "rc_screen=$?"
stamp "I77 traced pair U1"
python3 -u runs/I63/census.py runs/I77/screen-r1 --points U1 --arms NT,HT; echo "rc_trace=$?"

stamp "I79 L3-MBRIB control (no flag)"
python3 -u runs/I62/replay288.py runs/I79/control-r1 --updates 45; echo "rc_control=$?"
stamp "QUEUE_DONE"
