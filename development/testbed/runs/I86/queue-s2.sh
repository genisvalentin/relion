#!/usr/bin/env bash
# After the I64 triage census (runs/I64/bpcheck-r3, orphaned from runs/INT16/queue-l3v2.sh, which was stopped before
# its L3 part) finishes:
#  1. BP8 pair-capacity attribution: compute-sanitizer memcheck on the synthetic T=600 calls (runs/I64/bp8cap).
#  2. The r3 triage comparisons (maps, shells, poses), then sweep.
#  3. Build builds/I86b (wp/I86-shift-tables @ bf27570c = opt/int16 + I86-S2).
#  4. I86-S2 at U1: check mode, then off/on twice with maps kept (compared, swept).
#  5. I86-S2 at J14: off, on (timing), check mode.
# Launch from the testbed root. Never edit while running.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock

while pgrep -f "census.py runs/I64/bpcheck-r3" > /dev/null; do sleep 15; done

hdr "BP8 capacity: compute-sanitizer memcheck on synthetic calls"
D=runs/I64/bp8cap
python3 $D/gen.py $D/dumps > /dev/null
flock $L ./gpu_lock.sh bash -c "for c in B_T600_500 C_T600_all; do echo \"## \$c\"; LD_LIBRARY_PATH=/opt/cuda/current/lib64 /opt/cuda/current/bin/compute-sanitizer --tool memcheck --print-limit 4 $D/bp8_accum 1 $D/dumps/\$c.dump 2>&1 | head -60; done" > $D/sanitizer.out 2>&1
grep -E "^##|Invalid|of size|at .*cuda_kernel|ERROR SUMMARY|sync:" $D/sanitizer.out | head -30
rm -rf $D/dumps

hdr "I64 triage r3 comparisons"
D=runs/I64/bpcheck-r3
cat $D/summary.md 2>/dev/null | head -20
python3 runs/I64/mapcmp.py $D/U1-O.2 $D/U1-O.3 $D/U1-O.1 $D/U1-OLB.1 $D/U1-OB7.1 $D/U1-OTS.1 $D/U1-OBO.1 $D/U1-OBOLB.1 --json $D/mapcmp_vs_O2.json > $D/mapcmp_vs_O2.txt; echo rc_m1=$?
python3 runs/I64/shellcmp.py $D/U1-O.2 $D/U1-O.3 $D/U1-O.1 $D/U1-OLB.1 $D/U1-OB7.1 $D/U1-OTS.1 $D/U1-OBO.1 $D/U1-OBOLB.1 --json $D/shellcmp_vs_O2.json > $D/shellcmp_vs_O2.txt; echo rc_s1=$?
python3 runs/I64/shellcmp.py $D/U1-OBO.1 $D/U1-OBOLB.1 $D/U1-OLB.1 $D/U1-OB7.1 $D/U1-OTS.1 --json $D/shellcmp_vs_OBO1.json > $D/shellcmp_vs_OBO1.txt; echo rc_s2=$?
python3 runs/I64/posecmp.py $D/U1-O.2 $D/U1-O.3 $D/U1-O.1 $D/U1-OLB.1 $D/U1-OB7.1 $D/U1-OTS.1 $D/U1-OBO.1 $D/U1-OBOLB.1 > $D/posecmp.txt 2>&1; echo rc_pose=$?
head -40 $D/posecmp.txt
python3 tools/clean_runs.py --apply $D

hdr "I86-S2 build"
bash runs/I86/build_s2.sh bf27570cb2e801a4479b9809e1ac013169c72ae7 > runs/I86/build_s2.out 2>&1; echo rc_build=$?
tail -4 runs/I86/build_s2.out
grep -q I86B_BUILD_PASS runs/I86/build_s2.out || { hdr "BUILD FAILED"; exit 1; }

hdr "I86-S2 U1: check mode, then off/on x2 (maps kept)"
D=runs/I86/s2-r1
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms S2C.1,S20.1,S2.1,S20.2,S2.2
echo rc_u1=$?
python3 runs/I64/mapcmp.py $D/U1-S20.1 $D/U1-S20.2 $D/U1-S2.1 $D/U1-S2.2 --json $D/mapcmp_U1.json > $D/mapcmp_U1.txt; echo rc_m=$?
python3 runs/I64/shellcmp.py $D/U1-S20.1 $D/U1-S20.2 $D/U1-S2.1 $D/U1-S2.2 --json $D/shellcmp_U1.json > $D/shellcmp_U1.txt; echo rc_s=$?
python3 runs/I64/posecmp.py $D/U1-S20.1 $D/U1-S20.2 $D/U1-S2.1 $D/U1-S2.2 > $D/posecmp_U1.txt 2>&1; echo rc_p=$?
head -20 $D/posecmp_U1.txt
python3 tools/clean_runs.py --apply $D

hdr "I86-S2 J14: off, on, check mode"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J14 --arms S20.1,S2.1,S2C.1
echo rc_j14=$?
python3 tools/clean_runs.py --apply $D
hdr "QUEUE_I86_S2_DONE"
