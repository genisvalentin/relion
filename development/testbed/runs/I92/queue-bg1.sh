#!/usr/bin/env bash
# I92 step 1: do the I86 broad-posterior kernels (shift tables S2/2b, wavg groups S4; BP8 runs S3 is unconditional)
# engage on FIX-BG-L3, and what do they change in iteration 2 (the broad global iteration)?
# Same binary (builds/INT20 @ 51eaff78), ledger layout n3/j8, one GPU:
#   B20C  check mode (RELION_I86_TAB=2, RELION_I86_WGRP_CHECK=1): engagement counts and bitwise checks
#   B20 / B20X interleaved twice: default vs I86 tables and groups off (RELION_I86_TAB=0 RELION_I86_WGRP=0)
# Per-iteration wall from run_it*_optimiser.star mtimes. Maps deleted after recording; it002/it003 data STARs kept for
# pose comparisons.
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
D=$(realpath -m runs/I92/bg-r1)
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p "$D"
python3 tools/clean_runs.py --min-free-gb 60 > /dev/null
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
(cd builds/INT20 && sha256sum -c --quiet executables.sha256) || { echo "INT20 executables changed"; exit 1; }
run() {  # ARM ENV...
  local arm=$1; shift
  mkdir "$D/$arm"
  env "$@" RELION_BIN=/opt/relion-opt-tools/testbed/builds/INT20/bin OUTDIR="$D/$arm" NTHREADS=8 \
    ./gpu_lock.sh bash fixtures/L3.sh > "$D/$arm/run.log" 2>&1
  python3 - "$D/$arm" <<'EOF'
import sys, re, json, glob, os
d = sys.argv[1]
log = open(os.path.join(d, 'run.log'), errors='replace').read()
its = sorted(glob.glob(os.path.join(d, 'run_it[0-9][0-9][0-9]_optimiser.star')))
mt = [os.path.getmtime(p) for p in its]
per = {os.path.basename(b)[6:9].lstrip('0') or '0': round(t1 - t0, 1) for b, t0, t1 in zip(its[1:], mt, mt[1:])}
fin = os.path.join(d, 'run_model.star')
if os.path.exists(fin) and mt:
    per['final'] = round(os.path.getmtime(fin) - mt[-1], 1)
r = dict(wall=float((re.findall(r'WALL_SECONDS (\S+)', log) or ['nan'])[-1]), exit=(re.findall(r'EXIT_CODE (\S+)', log) or ['?'])[-1],
         final_res=(re.findall(r'Final resolution \(without masking\) is: (\S+)', log) or [None])[-1], per_iter=per,
         i86_tab=re.findall(r'I86_TAB images (\d+) skipped (\d+)', log),
         i86_tab_check=re.findall(r'I86_TAB_CHECK (\S+) comparisons (\d+) mismatches (\d+)', log),
         i86_wgrp_check=re.findall(r'I86_WGRP_CHECK (\S+) calls (\d+) comparisons (\d+) mismatches (\d+)', log))
json.dump(r, open(os.path.join(d, 'summary.json'), 'w'), indent=1)
print('I92_ARM', os.path.basename(d), json.dumps(r))
EOF
  find "$D/$arm" -name '*.mrc' -delete
  find "$D/$arm" -name 'run_it*_data.star' ! -name 'run_it002_data.star' ! -name 'run_it003_data.star' -delete
}
run B20C RELION_I86_TAB=2 RELION_I86_WGRP_CHECK=1
run B20.1
run B20X.1 RELION_I86_TAB=0 RELION_I86_WGRP=0
run B20.2
run B20X.2 RELION_I86_TAB=0 RELION_I86_WGRP=0
for X in B20X.1 B20.2 B20X.2; do
  for it in 002 003; do
    echo "== poses it$it B20.1 vs $X"
    python3 - "$D/B20.1/run_it${it}_data.star" "$D/$X/run_it${it}_data.star" <<'EOF'
import sys
sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I64')
from posecmp import blocks, wrap
A, B = blocks(sys.argv[1])['data_particles'], blocks(sys.argv[2])['data_particles']
ia = {c: A[0].index(c) for c in A[0]}; ib = {c: B[0].index(c) for c in B[0]}
key = lambda r, i: r[i['_rlnImageName']]
mb = {key(r, ib): r for r in B[1]}
n = moved = 0; worst = 0.
for r in A[1]:
    s = mb.get(key(r, ia))
    if s is None: continue
    n += 1
    d = max(abs(wrap(float(r[ia[c]]) - float(s[ib[c]]))) for c in ('_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi'))
    o = max(abs(float(r[ia[c]]) - float(s[ib[c]])) for c in ('_rlnOriginXAngst', '_rlnOriginYAngst'))
    worst = max(worst, d); moved += (d > 0.01 or o > 0.01)
print('changed', moved, 'of', n, 'max angle diff %.3f' % worst)
EOF
  done
done
du -sh "$D"
echo "== I92_BG1_DONE $(date +%T)"
