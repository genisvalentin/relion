#!/usr/bin/env bash
# I93 memory-pressure test, part 2: SUSTAINED pressure (as in q12, where the TRPV5 stack stayed ~8.8 of 13 GB resident).
# A hog (runs/I93/memhog.py) holds HOG_GB of hot anonymous memory for the whole run, so the kernel keeps reclaiming the
# stack's page cache. Same squeeze for every build; truncated TRPV5-50K (--auto_iter_max 9), n3/j4, PAD 1.
#   P23 opt/int23 (I93g)   P13 opt/int13 (V10-Ada)   P00 I93g, every I93 switch off   then P23b, P13b (second round)
# Reading: per-iteration excess vs the cached mem1 arms = cost of the pressure. If int23 suffers clearly more than int13
# under the same squeeze, its extra footprint matters; if P00 ~ P23, the I93 changes are not the cause.
set -euo pipefail
T=/opt/relion-opt-tools/testbed; cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING EXTRA_FLAGS RANK_WRAPPER GPU_LOCK_ALLOW_BUSY CUDA_MPS_PIPE_DIRECTORY
HOG_GB=${HOG_GB:?calibrated hog size}
D=$T/runs/I93/mem2
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p "$D"; echo "HOG_GB=$HOG_GB" > "$D/hog.txt"
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
for b in I93g V10-Ada; do (cd builds/$b && cat source.sha && sha256sum -c --quiet executables.sha256); done > "$D/builds.txt"
TS=$T/datasets/EMPIAR-10256/subset50k.mrcs
OFF="RELION_I93_INITOVL=0 RELION_I93_PREREAD=0 RELION_I93_HOSTLIST=0 RELION_I93_VOLPACK=0 RELION_I93_FAUXPACK=0 RELION_I93_D2CACT=0 RELION_I93_WAVGACT=0"
hdr() { echo "== $* $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }

arm() {  # NAME BUILD [ENV=VAL ...]
  local n=$1 b=$2; shift 2
  local A=$D/$n; mkdir -p "$A/run"
  {
    exec 8<>/tmp/relion-opt-build-or-bench.lock
    flock -x 8
    python3 runs/I93/stackcache.py warm "$TS" > "$A/cache.txt"
    python3 -u runs/I93/memhog.py "$HOG_GB" > "$A/hog.log" 2>&1 &
    local hog=$!
    for i in $(seq 120); do grep -q HOG_READY "$A/hog.log" && break; sleep 1; done
    grep -q HOG_READY "$A/hog.log"
    sleep 5
    python3 tools/mincore.py "$TS" >> "$A/cache.txt"
    echo "$*" > "$A/env.txt"
    env "$@" RELION_BIN=$T/builds/$b/bin OUTDIR=$A/run NTHREADS=4 PAD=1 EXTRA_FLAGS="--auto_iter_max 9" \
      ./gpu_lock.sh bash -c 'bash "$1/tools/runmon.sh" "$2/runmon.csv" "$$" "$3" & m1=$!; python3 "$1/runs/I93/memmon.py" "$2/memmon.csv" "$$" "$3" & m2=$!; trap "kill $m1 $m2 2>/dev/null || true" EXIT; bash "$4"' \
      _ "$T" "$A" "$TS" "$T/fixtures/TRPV5-50K.sh" > "$A/run.log" 2>&1 || true
    kill "$hog" 2>/dev/null || true
    wait "$hog" 2>/dev/null || true
    python3 tools/mincore.py "$TS" >> "$A/cache.txt"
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
print('MEM2_ARM', a.name, json.dumps(j))
for p in list(run.glob('*.mrc')) + list(run.glob('*_data.star')) + list(run.glob('*.mrcs')):
    p.unlink()
PY
}

hdr "sustained pressure HOG_GB=$HOG_GB"
arm P23  I93g
arm P13  V10-Ada
arm P00  I93g $OFF
arm P23b I93g
arm P13b V10-Ada
python3 runs/I93/stackcache.py evict "$TS" 1.0
hdr "summary"
python3 runs/I93/mem1_summary.py "$D"
hdr "QUEUE_I93_MEM2_DONE"
