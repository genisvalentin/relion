#!/usr/bin/env bash
# Verify the default-on build without relying on any flag to enable the change.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
H=$(dirname "$(realpath "$0")")
D=$(realpath -m "${1:?fresh result directory required}")
B=H7FineDefault
SHA=bca0d4902e7a69d68285e1650ff2ddab2f587e12
[[ ! -e $D && $(< "$T/builds/$B/source.sha") == "$SHA" ]]
[[ $(< "$T/builds/H14c/source.sha") == 3b93b77b6fbde30b6d4094e4713757ed7853a2e7 ]]
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
mkdir -p "$D"
for b in "$B" H14c; do
  (cd "$T/builds/$b" && cat source.sha && sha256sum -c executables.sha256) > "$D/$b.txt"
done
FINE_CAND_DEFAULT=1 bash "$H/screen-h7-fine-barrier.sh" "$D/l2" "$B" "$SHA" | tee "$D/l2.log"
grep -qx 'FINE_BARRIER_L2_SCREEN_COMPLETE' "$D/l2.log"
unset GPU_LOCK_ALLOW_BUSY EXTRA_FLAGS NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER
export OPENBLAS_NUM_THREADS=1
ps -eo pid,pcpu,etime,comm --sort=-pcpu > "$D/processes.txt"
O="$D/warm" B=H14c GATES=0 ARMS='warm8:NTHREADS=8' bash "$T/runs/H10/ab.sh" > "$D/warm.log" 2>&1
grep -qx 'EXIT_CODE 0' "$D/warm/warm8/run.log"
O="$D/paired" B="$B" ARMS='base8a:BUILD=H14c,NTHREADS=8 cand8a:NTHREADS=8 cand8b:NTHREADS=8 base8b:BUILD=H14c,NTHREADS=8 cand12:NTHREADS=12 cand16:NTHREADS=16' bash "$T/runs/H10/ab.sh" > "$D/ab.log" 2>&1
for a in base8a cand8a cand8b base8b cand12 cand16; do
  R=$D/paired/$a
  grep -qx 'EXIT_CODE 0' "$R/run.log"
  test -s "$R/run/pp/postprocess.star"
  python3 "$T/tools/refine_report.py" table "$R" --md "$R/iterations.md" --json "$R/iterations.json" > /dev/null
done
python3 "$T/tools/refine_report.py" fsc "opt-int12=$D/paired/base8a@final" "default-on=$D/paired/cand8a@final" --svg "$D/fsc.svg" --md "$D/fsc.md" --diff > /dev/null
python3 - "$D" <<'PY' | tee "$D/summary.txt"
from pathlib import Path
from statistics import median
import re, sys
p = Path(sys.argv[1]); s = (p / 'ab.log').read_text()
assert s.endswith('JSCALE_DONE\n')
gates = re.findall(r'0\.10 A=(\w+); strict=(\w+)', s)
assert len(gates) == 9 and set(gates) == {('PASS', 'PASS')}, gates
assert sum('RELION_H7_FINE_ELIDE_BARRIERS' in x.read_text() for x in p.glob('paired/*/arm_env.txt')) == 0
frames = {a: (float(w), int(n)) for a, w, n in re.findall(r'^(\w+) WALL_SECONDS (\S+) EXIT_CODE 0 iters=(\d+)', s, re.M)}
assert len(frames) == 6 and set(n for _, n in frames.values()) == {21}
controls = [frames[f'base8{i}'][0] for i in 'ab']; cand = [frames[f'cand8{i}'][0] for i in 'ab']
delta = [(c/b-1)*100 for b,c in zip(controls,cand)]
print('control', controls, 'candidate', cand, 'j12/j16', frames['cand12'][0], frames['cand16'][0])
print('paired changes', [round(d, 2) for d in delta], 'percent')
print(f'candidate median {median(cand):.2f} s, {601.0/median(cand):.3f}x vs pinned baseline')
assert min(delta) <= 1.0, ('more than 1% regression in both pairs', delta)
print('FINE_DEFAULT_L3_GATES_PASS')
PY
