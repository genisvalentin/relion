#!/usr/bin/env bash
# I64 kernel triage at U1 (maps and poses kept, compared, swept): BP8 x3 (O; the first run of r1/r2 was the odd one in
# LSU half 2), upstream (OBO), BB7 (OB7), scalar tiled (OTS), and BP8/upstream with CUDA_LAUNCH_BLOCKING=1 (OLB/OBOLB).
# Then the INT16 L3-MBRIB qualification on the FIX-RIB-MB6K v2 restart: two INT16 runs and a native V11-Ada repeat in
# the same session (bracket with the v2 native-a control from 12:02), gates/walls. Launch from the testbed root.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock

hdr "I64 kernel triage at U1"
D=runs/I64/bpcheck-r3
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms O.1,O.2,OBO.1,OB7.1,OTS.1,OLB.1,OBOLB.1,O.3
echo rc_triage=$?
python3 runs/I64/mapcmp.py $D/U1-O.2 $D/U1-O.3 $D/U1-O.1 $D/U1-OLB.1 $D/U1-OB7.1 $D/U1-OTS.1 $D/U1-OBO.1 $D/U1-OBOLB.1 --json $D/mapcmp_vs_O2.json; echo rc_m1=$?
python3 runs/I64/shellcmp.py $D/U1-O.2 $D/U1-O.3 $D/U1-O.1 $D/U1-OLB.1 $D/U1-OB7.1 $D/U1-OTS.1 $D/U1-OBO.1 $D/U1-OBOLB.1 --json $D/shellcmp_vs_O2.json > $D/shellcmp_vs_O2.txt; echo rc_s1=$?
python3 runs/I64/shellcmp.py $D/U1-OBO.1 $D/U1-OBOLB.1 $D/U1-OLB.1 $D/U1-OB7.1 $D/U1-OTS.1 --json $D/shellcmp_vs_OBO1.json > $D/shellcmp_vs_OBO1.txt; echo rc_s2=$?
python3 runs/I64/posecmp.py $D/U1-O.2 $D/U1-O.3 $D/U1-O.1 $D/U1-OLB.1 $D/U1-OB7.1 $D/U1-OTS.1 $D/U1-OBO.1 $D/U1-OBOLB.1 > $D/posecmp.txt 2>&1; echo rc_pose=$?
cat $D/posecmp.txt | head -60
python3 tools/clean_runs.py --apply $D
hdr "I64_TRIAGE_DONE"

for r in 1 2; do
  hdr "L3-MBRIB INT16 run $r"
  flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT16/l3v2-r$r --build INT16; echo rc_l3_r$r=$?
done
hdr "L3-MBRIB native V11-Ada repeat (session bracket)"
flock $L ./gpu_lock.sh python3 -u runs/I66/l3.py runs/INT16/native-v2-r1 --build V11-Ada; echo rc_native=$?
python3 runs/I62/gate_mb.py runs/INT16/l3v2-r1 runs/INT16/l3v2-r2 runs/INT16/native-v2-r1 --json runs/INT16/l3v2-gates.json
python3 runs/I62/gate_mb.py --control runs/INT16/native-v2-r1 runs/INT16/l3v2-r1 runs/INT16/l3v2-r2 --json runs/INT16/l3v2-gates-vs-repeat.json
hdr "QUEUE_INT16_L3V2_DONE"
