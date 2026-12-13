#!/usr/bin/env bash
# I93 memory-pressure test (user request 2026-12-10, evening): were the slower q12 TRPV5/RIB transfer walls caused by
# page-cache eviction of the particle stack (external memory pressure) or by an opt/int23 change?
# Truncated refinements (--auto_iter_max 9: CC it1, global order 2/3 iterations 2-9), n3/j4, PAD 1, as in q12.
# TRPV5-50K: T23w  opt/int23 (I93g), stack fully cached          T13w  opt/int13 (V10-Ada, rebuilt from tag relion-opt-v10 = q12 record tree), cached
#            T00w  I93g with every I93 switch off, cached         T23c  I93g, 33% of the stack evicted (q12: 8.8/13 GB)
#            T13c  opt/int13, 33% evicted                         T23w2 I93g cached (repeat)
# RIB-30K:   R23w  I93g cached                                    R13w  opt/int13 cached
# Memory evidence per arm (runs/I93/memmon.py): rank RSS/HWM, cgroup anon/file, reclaim scans/refaults, major faults, PSI.
# Pre-registered reading: if cached T23w ~ T13w ~ T00w per iteration while T23c/T13c reproduce the q12 excess
# (+13-17 s/iteration on TRPV5), the slowdown is page-cache residency, not code. If I93g needs more memory than the
# all-off arm (RSS/HWM, reclaim) or only the I93 arms slow down, bisect the switches and remove the offending change.
set -euo pipefail
T=/opt/relion-opt-tools/testbed; cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING EXTRA_FLAGS RANK_WRAPPER GPU_LOCK_ALLOW_BUSY CUDA_MPS_PIPE_DIRECTORY
D=$T/runs/I93/mem1
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p "$D"
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
for b in I93g V10-Ada; do (cd builds/$b && cat source.sha && sha256sum -c --quiet executables.sha256); done > "$D/builds.txt"
TS=$T/datasets/EMPIAR-10256/subset50k.mrcs
RS=$T/datasets/EMPIAR-10028/30k/subset.mrcs
OFF="RELION_I93_INITOVL=0 RELION_I93_PREREAD=0 RELION_I93_HOSTLIST=0 RELION_I93_VOLPACK=0 RELION_I93_FAUXPACK=0 RELION_I93_D2CACT=0 RELION_I93_WAVGACT=0"
hdr() { echo "== $* $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }

arm() {  # NAME BUILD STACK FIXTURE EVICT_FRACTION [ENV=VAL ...]
  local n=$1 b=$2 s=$3 fx=$4 ev=$5; shift 5
  local A=$D/$n; mkdir -p "$A/run"
  {
    exec 8<>/tmp/relion-opt-build-or-bench.lock
    flock -x 8
    python3 runs/I93/stackcache.py warm "$s" > "$A/cache.txt"
    if [[ $ev != 0 ]]; then python3 runs/I93/stackcache.py evict "$s" "$ev" >> "$A/cache.txt"; fi
    echo "$*" > "$A/env.txt"
    env "$@" RELION_BIN=$T/builds/$b/bin OUTDIR=$A/run NTHREADS=4 PAD=1 EXTRA_FLAGS="--auto_iter_max 9" \
      ./gpu_lock.sh bash -c 'bash "$1/tools/runmon.sh" "$2/runmon.csv" "$$" "$3" & m1=$!; python3 "$1/runs/I93/memmon.py" "$2/memmon.csv" "$$" "$3" & m2=$!; trap "kill $m1 $m2 2>/dev/null || true" EXIT; bash "$4"' \
      _ "$T" "$A" "$s" "$T/fixtures/$fx" > "$A/run.log" 2>&1 || true
    python3 tools/mincore.py "$s" >> "$A/cache.txt"
  }
  python3 - "$A" <<'PY'
import pathlib, sys, re, json
a = pathlib.Path(sys.argv[1]); run = a / 'run'
st = sorted(run.glob('run_it*_optimiser.star'))
t = {int(re.search(r'it(\d+)', p.name).group(1)): p.stat().st_mtime for p in st}
per = {k: round(t[k] - t[k - 1], 1) for k in sorted(t) if k - 1 in t}
log = (a / 'run.log').read_text(errors='replace')
w = re.search(r'WALL_SECONDS ([\d.]+)', log); e = re.search(r'EXIT_CODE (\d+)', log)
cache = (a / 'cache.txt').read_text().split('\n')
j = dict(wall=float(w.group(1)) if w else None, exit=e.group(1) if e else None, per_iter=per,
         it2_9=round(sum(v for k, v in per.items() if 2 <= k <= 9), 1), cache=[c for c in cache if c])
(a / 'summary.json').write_text(json.dumps(j))
print('MEM1_ARM', a.name, json.dumps(j))
for p in list(run.glob('*.mrc')) + list(run.glob('*_data.star')) + list(run.glob('*.mrcs')):
    p.unlink()
PY
}

hdr "TRPV5 round"
arm T23w  I93g          "$TS" TRPV5-50K.sh 0
arm T13w V10-Ada "$TS" TRPV5-50K.sh 0
arm T00w  I93g          "$TS" TRPV5-50K.sh 0 $OFF
arm T23c  I93g          "$TS" TRPV5-50K.sh 0.33
arm T13c V10-Ada "$TS" TRPV5-50K.sh 0.33
arm T23w2 I93g          "$TS" TRPV5-50K.sh 0
python3 runs/I93/stackcache.py evict "$TS" 1.0
hdr "RIB round"
arm R23w  I93g          "$RS" RIB30K.sh 0
arm R13w V10-Ada "$RS" RIB30K.sh 0
python3 runs/I93/stackcache.py evict "$RS" 1.0
hdr "summary"
python3 runs/I93/mem1_summary.py "$D"
hdr "QUEUE_I93_MEM1_DONE"
