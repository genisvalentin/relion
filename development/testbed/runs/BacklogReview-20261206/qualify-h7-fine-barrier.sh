#!/usr/bin/env bash
# Candidate stays opt-in. Requires successful L2; all L3 diagnostics say whether on/off gains replicate.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
HERE=$(dirname "$(realpath "$0")")
D=$(realpath -m "${1:?fresh result directory required}")
B=H7FineBarrier
SHA=5b724019845758b43cd1d2ec8a7c2bc306f1f2cd
[[ ! -e $D && $(< "$T/builds/$B/source.sha") == "$SHA" ]]
mkdir -p "$D"
bash "$HERE/screen-h7-fine-barrier.sh" "$D/l2" "$B" "$SHA" | tee "$D/l2.log"
grep -qx 'FINE_BARRIER_L2_SCREEN_COMPLETE' "$D/l2.log"
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
(cd "$T/builds/$B" && cat source.sha && sha256sum -c executables.sha256) > "$D/build.txt"
unset GPU_LOCK_ALLOW_BUSY EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER
export OPENBLAS_NUM_THREADS=1
ps -eo pid,pcpu,etime,comm --sort=-pcpu > "$D/processes.txt"
O="$D/warm" B="$B" GATES=0 ARMS='warm8:NTHREADS=8' bash "$T/runs/H10/ab.sh" > "$D/warm.log" 2>&1
grep -qx 'EXIT_CODE 0' "$D/warm/warm8/run.log"
O="$D/paired" B="$B" ARMS='base8a:NTHREADS=8 cand8a:NTHREADS=8,RELION_H7_FINE_ELIDE_BARRIERS=1 cand8b:NTHREADS=8,RELION_H7_FINE_ELIDE_BARRIERS=1 base8b:NTHREADS=8 base8c:NTHREADS=8 cand8c:NTHREADS=8,RELION_H7_FINE_ELIDE_BARRIERS=1 cand12:NTHREADS=12,RELION_H7_FINE_ELIDE_BARRIERS=1 cand16:NTHREADS=16,RELION_H7_FINE_ELIDE_BARRIERS=1' bash "$T/runs/H10/ab.sh" > "$D/ab.log" 2>&1
bash "$HERE/report-h14c-i56.sh" "$D" > "$D/summary.txt"
grep -qx 'ALL_GATES_PASS' "$D/summary.txt"
grep -E '^(paired median|candidate j12|.* vs pinned v1|ALL_GATES_PASS)' "$D/summary.txt"
echo FINE_BARRIER_L3_SCREEN_COMPLETE
