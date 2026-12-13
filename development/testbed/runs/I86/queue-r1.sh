#!/usr/bin/env bash
# I86 build + screen and the I64 back-projection map check, on the FIX-RIB-MB6K v2 replay checkpoints.
# Launch from the testbed root (takes the bench lock per step, gpu_lock.sh per GPU step). Never edit while running.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg)"; }
L=/tmp/relion-opt-build-or-bench.lock

hdr "I86 build e3e4e9e5"
bash runs/I86/build.sh e3e4e9e5591a08733a57f69df1bfe074728b302e > runs/I86/build.out 2>&1; echo rc_build=$?
tail -2 runs/I86/build.out

hdr "I64 BP correctness at U1: BP8 repeat floor vs upstream kernel (maps kept, compared, then swept)"
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/I64/bpcheck-r1 --points U1 --arms O.1,O.2,OBO.1
echo rc_bpcheck=$?
python3 runs/I64/mapcmp.py runs/I64/bpcheck-r1/U1-O.1 runs/I64/bpcheck-r1/U1-O.2 runs/I64/bpcheck-r1/U1-OBO.1 \
    --json runs/I64/bpcheck-r1/mapcmp.json; echo rc_mapcmp=$?
python3 tools/clean_runs.py --apply runs/I64/bpcheck-r1

hdr "I86 screen U1, U7 (QS counters, then Q/Q0 interleaved)"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/I86/screen-r1 --points U1,U7 --arms QS,Q.1,Q0.1,Q0.2,Q.2
echo rc_u=$?
hdr "I86 screen J14 (QS counters, Q, Q0)"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/I86/screen-r1 --points J14 --arms QS,Q.1,Q0.1
echo rc_j=$?
python3 runs/I77/summarize.py runs/I86/screen-r1 --md runs/I86/screen-r1/summary.md --json runs/I86/screen-r1/summary.json \
    | grep -E '^\| (U1|U7|J14) \| [A-Za-z0-9]+ \| [0-9]'
grep -a -h I86_STATS runs/I86/screen-r1/*-QS/run.log
python3 tools/clean_runs.py --apply runs/I86/screen-r1
hdr "QUEUE_I86_R1_DONE"
