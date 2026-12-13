#!/usr/bin/env bash
# H15: verify lifetime fix against v10, with trace results never used as timings.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
H=$T/runs/H15
B=H15Lifetime
D=$(realpath -m "${1:?fresh result directory required}")
probe=$T/runs/BacklogReview-20261206/probe-event-teardown.sh
lock=/tmp/relion-opt-build-or-bench.lock
flock "$lock" grep -qx H15_STREAM_LIFETIME_PASS "$H/unit-green.out"
[[ ! -e $D && $(< "$T/builds/$B/source.sha") == b779f5978ae3b56de4e4c58f8e43870c0913c66f ]]
[[ $(< "$T/builds/H7FineDefault/source.sha") == bca0d4902e7a69d68285e1650ff2ddab2f587e12 ]]
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
mkdir -p "$D"
for b in H7FineDefault "$B"; do
  (cd "$T/builds/$b" && cat source.sha && sha256sum -c executables.sha256) > "$D/$b.txt"
done
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export OPENBLAS_NUM_THREADS=1 NTHREADS=4
unset EXTRA_FLAGS LAUNCH GPU_LOCK_ALLOW_BUSY NRANKS PREREAD POOL RANK_WRAPPER INI_HIGH LOCAL_ORDER SUBSET CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for v in ${!RELION_@}; do unset "$v"; done
for r in G3 L5; do
  for arm in base candidate; do
    build=H7FineDefault; [[ $arm == base ]] || build=$B
    dir=$D/l2/$r/$arm; mkdir -p "$dir"
    flock "$lock" "$T/gpu_lock.sh" env RELION_BIN="$T/builds/$build/bin" OUTDIR="$dir/run" bash "$T/fixtures/regimes/$r.sh" > "$dir/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$dir/run.log"
  done
  p=$D/l2/$r
  a=$p/base/run/run_it001; b=$p/candidate/run/run_it001
  flock "$lock" python3 "$T/runs/H7/s6/pose_ident.py" "${a}_data.star" "${b}_data.star" > "$p/poses.txt"
  flock "$lock" python3 "$T/tools/compare_runs.py" "${a}_data.star" "${b}_data.star" --mapA "${a}_class001.mrc" --mapB "${b}_class001.mrc" --json "$p/compare.json" > "$p/maps.txt"
done
python3 - "$D" "$T" <<'PY' | tee "$D/l2.txt"
import json, re, sys
from pathlib import Path
p,t=map(Path,sys.argv[1:])
gates=json.loads((t/'fixtures/thresholds_pad1.json').read_text())['regimes']
for r in ('G3','L5'):
    q=p/'l2'/r
    result=json.loads((q/'compare.json').read_text()); a=result['A_vs_B']; maps=result['maps']
    pose=(q/'poses.txt').read_text()
    assert a['n_A'] == a['n_B'] == a['n_matched'] == 1000, (r,a['n_matched'])
    assert 'POSE_IDENTICAL=1' in pose and re.search(r'rlnNrOfSignificantSamples\s+differ\s+0\b',pose), (r,pose)
    g=gates[r]['exact_thresholds']; fsc=min(maps['fsc'])
    assert len(maps['fsc']) == min(maps['shape'])//2+1 and fsc >= g['map_fsc_min'], (r,fsc)
    dp,dl=(max(abs(a[key]['min']),abs(a[key]['max'])) for key in ('delta_maxValueProbDistribution','delta_LogLikeliContribution'))
    assert dp <= g['dpmax_absmax']+1e-10 and dl <= g['dloglik_absmax']+1e-10, (r,dp,dl,g)
    print(f'{r} 1000 matches; poses/significant counts identical; FSC min {fsc:.12f}; max pmax {dp:.6g}; max LL {dl:.6g}')
PY
for arm in trace-a trace-b trace-c; do
  TRACE_MODE=cuda,nvtx PROBE_EXTRA_FLAGS=' ' timeout 360 bash "$probe" "$D/$arm" "$B" RELION_H8_MEMPROBE=0 > "$D/$arm.out" 2>&1
  test -s "$D/$arm/trace.nsys-rep"
  grep -qx 'EXIT_CODE 0' "$D/$arm/run.log"
  test -s "$D/$arm/run/run_model.star"
  test -s "$D/$arm/run/run_class001.mrc"
  test -s "$D/$arm/run/run_it020_half1_model.star"
  printf 'H15_TRACE_PASS %s\n' "$arm" | tee -a "$D/trace-receipt.txt"
done
unset NTHREADS
O="$D/l3" B="$B" ARMS='base:NTHREADS=8,BUILD=H7FineDefault cand1:NTHREADS=8 cand2:NTHREADS=8' bash "$T/runs/H10/ab.sh" > "$D/l3.txt" 2>&1
python3 - "$D/l3.txt" <<'PY'
import re,sys
from pathlib import Path
text=Path(sys.argv[1]).read_text()
rows=re.findall(r'^(base|cand[12]) WALL_SECONDS (\S+) EXIT_CODE 0 iters=21$',text,re.M)
gates=re.findall(r'0\.10 A=(\w+); strict=(\w+)',text)
assert [name for name,_ in rows] == ['base','cand1','cand2'] and text.endswith('JSCALE_DONE\n'), text
assert gates == [('PASS','PASS')]*4, text
print(text,end='')
print('H15_QUALIFICATION_PASS')
PY
