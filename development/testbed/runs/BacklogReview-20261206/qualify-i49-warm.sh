#!/usr/bin/env bash
# I49: fixed-layout CUDA MPI retention screen; timings exclude diagnostic scopes.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
H=$(dirname "$(realpath "$0")")
D=$(realpath -m "${1:?fresh output directory required}")
B=I49Warm
SHA=71fafeb90d49c92e494e7b90fa8317d6aed1acce
[[ ! -e $D && $(< "$T/builds/$B/source.sha") == "$SHA" ]]
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
mkdir -p "$D"
(cd "$T/builds/$B" && cat source.sha && sha256sum -c executables.sha256) > "$D/build.txt"
flock /tmp/relion-opt-build-or-bench.lock python3 "$H/test-i49-warm.py" "$T/src/wt/I49Warm" "$T/builds/$B" "$D/test-i49-retain" | tee "$D/unit.log"
export OPENBLAS_NUM_THREADS=1
unset GPU_LOCK_ALLOW_BUSY NRANKS EXTRA_FLAGS POOL PREREAD RANK_WRAPPER INI_HIGH LOCAL_ORDER
O="$D/warm" B=$B GATES=0 ARMS='warm:NTHREADS=8' bash "$T/runs/H10/ab.sh" > "$D/warm.log" 2>&1
grep -qx 'EXIT_CODE 0' "$D/warm/warm/run.log"
O="$D/timed" B=$B ARMS='base8a:NTHREADS=8 cand8a:NTHREADS=8,RELION_I49_KEEP_FOURIER_HOST=1 cand8b:NTHREADS=8,RELION_I49_KEEP_FOURIER_HOST=1 base8b:NTHREADS=8 base8c:NTHREADS=8 cand8c:NTHREADS=8,RELION_I49_KEEP_FOURIER_HOST=1 cand12:NTHREADS=12,RELION_I49_KEEP_FOURIER_HOST=1 cand16:NTHREADS=16,RELION_I49_KEEP_FOURIER_HOST=1' bash "$T/runs/H10/ab.sh" > "$D/timed.log" 2>&1
O="$D/diag" B=$B ARMS='diagBase:NTHREADS=8,RELION_MSTEP_TIMERS=1 diagCand:NTHREADS=8,RELION_MSTEP_TIMERS=1,RELION_I49_KEEP_FOURIER_HOST=1' bash "$T/runs/H10/ab.sh" > "$D/diag.log" 2>&1
for a in warm/warm timed/{base8a,cand8a,cand8b,base8b,base8c,cand8c,cand12,cand16} diag/{diagBase,diagCand}; do
  R=$D/$a
  grep -qx 'EXIT_CODE 0' "$R/run.log"
  python3 "$T/tools/refine_report.py" table "$R" --md "$R/iterations.md" --json "$R/iterations.json" >/dev/null
  if [[ $a != warm/* ]]; then test -s "$R/run/pp/postprocess.star"; fi
done
python3 "$T/tools/refine_report.py" fsc "off=$D/timed/base8a@final" "on=$D/timed/cand8a@final" --svg "$D/fsc.svg" --md "$D/fsc.md" --diff >/dev/null
python3 - "$D" <<'PY' | tee "$D/summary.txt"
import re, sys, statistics
from pathlib import Path
p = Path(sys.argv[1]); s = (p/'timed.log').read_text(); d = (p/'diag.log').read_text()
assert all(x.endswith('JSCALE_DONE\n') for x in (s,d))
found = re.findall(r'0\.10 A=(\w+); strict=(\w+)', s)
assert len(found) == 12 and set(found) == {('PASS', 'PASS')}, found
assert '0.10 A=PASS; strict=PASS' in d
wall = {name:float(t) for name,t,n in re.findall(r'^(\w+) WALL_SECONDS ([\d.]+) EXIT_CODE 0 iters=(\d+)',s,re.M) if n=='21'}
assert len(wall)==8, wall
b = [wall['base8'+c] for c in 'abc']; c = [wall['cand8'+c] for c in 'abc']
delta = [100*(v/u-1) for u,v in zip(b,c)]
print('base', b, 'candidate', c, 'paired %', [round(v,2) for v in delta], 'median', round(statistics.median(delta),2), 'j12',wall['cand12'],'j16',wall['cand16'])
keys = ('P: Fourier model D2H enqueue','P: computeFourierTransformMap','P:  TIMING_FAUX','E: retained Fourier host capacity','P: reused Fourier host capacity')
for a in ['diagBase','diagCand']:
    log=(p/'diag'/a/'run.log').read_text(errors='replace')
    rows={(int(rank),k.strip()):(float(t),int(n)) for rank,k,t,n in re.findall(r'^MSTEP rank=(\d+)\s+(.*?)\s+wall_s\s+(\S+)\s+calls\s+(\d+)',log,re.M)}
    for rank in [1,2]:
        for k in keys:
            v=rows.get((rank,k))
            assert v is not None or k in keys[-2:] and a=='diagBase', (a,rank,k)
            print(a,rank,k,v)
print('I49_WARM_SCREEN_COMPLETE')
PY
