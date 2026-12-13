#!/usr/bin/env bash
# One warm-up, then a matched test of I56 on the barrier-fixed candidate.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
export O=${1:?Pass a fresh result directory}
[[ ! -e $O ]]
mkdir -p "$O"
export B=H14c OPENBLAS_NUM_THREADS=1
unset GPU_LOCK_ALLOW_BUSY EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER
[[ $(<"$T/builds/$B/source.sha") == 3b93b77b6fbde30b6d4094e4713757ed7853a2e7 ]]
(cd "$T/builds/$B" && sha256sum -c executables.sha256) > "$O/build-receipt.txt"
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
ps -eo pid,pcpu,etime,args --sort=-pcpu > "$O/processes.txt"
# ab.sh scores and cleans intermediate maps. Only fresh directories beneath O are used.
O="$O/warm" GATES=0 ARMS='warm8:NTHREADS=8' bash "$T/runs/H10/ab.sh" > "$O/warm.log" 2>&1
grep -qx 'EXIT_CODE 0' "$O/warm/warm8/run.log"
O="$O/paired" ARMS='base8a:NTHREADS=8 cand8a:NTHREADS=8,RELION_PREP_PRIORITY=1 cand8b:NTHREADS=8,RELION_PREP_PRIORITY=1 base8b:NTHREADS=8 base8c:NTHREADS=8 cand8c:NTHREADS=8,RELION_PREP_PRIORITY=1 cand12:NTHREADS=12,RELION_PREP_PRIORITY=1 cand16:NTHREADS=16,RELION_PREP_PRIORITY=1' bash "$T/runs/H10/ab.sh" > "$O/ab.log" 2>&1
bash "$(dirname -- "$0")/report-h14c-i56.sh" "$O" > "$O/summary.txt"
printf 'CAMPAIGN_COMPLETE %s\n' "$O"
