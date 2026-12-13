#!/usr/bin/env bash
# I93/I92 transfer qualification of the final candidate builds/I93e (b1607906 = opt/int21 + I93 S1/S2/S4/V1) on
# L3-MBRIB v3 (FIX-RIB-MB6K 288-grid restart): one run (L3 budget rule), per-body POL-GATES vs the v3 native control and
# vs INT20 l3-r1 (same fixture, the multi-body reference of the base line). Owner session only.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I93/q7-mbrib
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
(cd builds/I93e && sha256sum -c --quiet executables.sha256) || { hdr "I93e executables changed"; exit 1; }
while pgrep -x cc1plus > /dev/null || pgrep -x cicc > /dev/null || pgrep -x ptxas > /dev/null || pgrep -f relion_motion_refine > /dev/null; do sleep 10; done
hdr "L3-MBRIB v3 I93e r1"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py $D --build I93e; echo rc_l3=$?
grep -h "I93" $D/run.log | sed 's/rank=[0-9]* //' | sort | uniq -c | head -8
python3 runs/I62/gate_mb.py $D --json runs/I93/q7-gates.json; echo rc_gate_native=$?
python3 runs/I62/gate_mb.py --control runs/INT20/l3-r1 $D --json runs/I93/q7-gates-vs-int20.json; echo rc_gate_int20=$?
hdr "QUEUE_I93_Q7_DONE"
