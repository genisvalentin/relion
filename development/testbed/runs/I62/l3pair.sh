#!/usr/bin/env bash
# Two L3-MBRIB candidate runs of one build on the FIX-RIB-MB6K v2 restart, then the gate/wall summary against the v2
# native-a control. usage: l3pair.sh BUILD OUT_PREFIX   (e.g. l3pair.sh INT16 runs/INT16/l3v2  -> ...-r1, ...-r2)
# Launch from the testbed root; takes the bench lock and gpu_lock.sh per run. Each run is swept by l3.py after scoring.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH
B=${1:?build}; O=${2:?out prefix}
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
for r in 1 2; do
  hdr "L3-MBRIB $B run $r -> $O-r$r"
  flock /tmp/relion-opt-build-or-bench.lock ./gpu_lock.sh python3 -u runs/I66/l3.py "$O-r$r" --build "$B"
  echo rc_l3_r$r=$?
done
python3 runs/I62/gate_mb.py "$O-r1" "$O-r2" --json "$O-gates.json"
hdr "L3PAIR_DONE $B"
