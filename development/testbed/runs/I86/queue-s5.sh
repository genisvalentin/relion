#!/usr/bin/env bash
# I86 slice 5 (wp/I86-bp8-occ @ $1 = opt/int18 + run-time BP8 variants, RELION_I86_BP8V): does BP8 gain from occupancy?
#  c2 (default, SASS-identical to INT18: two held cells, 128 registers, 4 blocks/SM), c1 (one cell, 64 registers),
#  c2b5 (two cells capped at 96 registers, small spills), c1b10 (one cell capped at 48 registers).
#  1. Offline: J12 capture on INT18 (FIX-RIB-MB6K v3); runs/I64/bp8_dacc.cu built once per variant (BP8_DEFAULT_*):
#     every variant vs the exact (double) accumulation per call-size group; runs/I86/s5/bp8_time.cu: isolated kernel
#     times of all variants on every rank-1 call (production table path and orientation-range policy); memcheck of both.
#  2. Build builds/I86g. U1: S5 twice (atomic-order floor) and each variant once, maps kept and compared with S5.1.
#  3. J12 interleaved (A B.. ..B A) with c2 and the variants whose isolated total is <= 0.95 of c2 (pre-registered).
# Pre-registered rule: runs/I86/s5-rule.md (vault Issues/I86.md, slice 5). Launch from the testbed root (owner session).
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
sha=${1:?pinned sha of wp/I86-bp8-occ}
L=/tmp/relion-opt-build-or-bench.lock
NV=/opt/cuda/current/bin/nvcc
D=runs/I86/s5-r1
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
[[ $(git -C src/wt/I86g rev-parse HEAD) == "$sha" && -z $(git -C src/wt/I86g status --porcelain) ]] || { echo "worktree not at $sha or dirty"; exit 2; }
mkdir -p $D/src
git -C src/wt/I86g archive "$sha" src | tar -x -C $D/src
hdr "harness builds (bp8_dacc per variant)"
declare -A VF=([c2]="-DBP8_DEFAULT_CELLS=2 -DBP8_DEFAULT_MINB=0" [c1]="-DBP8_DEFAULT_CELLS=1 -DBP8_DEFAULT_MINB=0"
               [c2b5]="-DBP8_DEFAULT_CELLS=2 -DBP8_DEFAULT_MINB=5" [c1b10]="-DBP8_DEFAULT_CELLS=1 -DBP8_DEFAULT_MINB=10")
for X in c2 c1 c2b5 c1b10; do
  flock $L $NV -O3 -lineinfo --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp ${VF[$X]} -I $D/src \
    runs/I64/bp8_dacc.cu -o $D/dacc_$X > $D/build_$X.log 2>&1; echo rc_harness_$X=$?
  [[ -x $D/dacc_$X ]] || { hdr "HARNESS BUILD FAILED $X"; exit 1; }
done
flock $L $NV -O3 -lineinfo --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp -I $D/src \
  runs/I86/s5/bp8_time.cu -o $D/bp8_time > $D/build_time.log 2>&1; echo rc_harness_time=$?
[[ -x $D/bp8_time ]] || { hdr "HARNESS BUILD FAILED bp8_time"; exit 1; }
hdr "capture at J12 (INT18, v3)"
CAP_AT=400 CAP_N=500 CAP_STEP=9 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J12 --arms N18CAP.1
echo rc_cap=$?
hdr "replay: every variant vs exact"
for X in c2 c1 c2b5 c1b10; do
  echo "#### $X"
  LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh python3 -u runs/I64/daccreplay.py $D/J12-N18CAP.1/bp8dump $D/dacc_$X $D/replay_$X \
    | grep -E "^==|^[0-9]+ dumps|^real|^imag|^ratio|^weight|shell 1/8|shell 8/8"
done
hdr "isolated kernel times: all variants on every rank-1 call (3 repetitions, median)"
ls $D/J12-N18CAP.1/bp8dump/r1.dump.* | sort -V > $D/time_calls.txt
LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh $D/bp8_time 3 $(cat $D/time_calls.txt) > $D/bp8_time.tsv 2>&1; echo rc_time=$?
grep -E "^variant|^sync|^TOTAL_MS" $D/bp8_time.tsv
hdr "memcheck: five of the largest calls; bp8_time (all variants, table path) and bp8_dacc per variant (NY=1 and 7)"
H=$(awk -F'\t' 'NR>1 {print $3"\t"$1}' $D/replay_c2/calls.tsv | sort -nr | head -5 | cut -f2 | sed "s#^#$D/J12-N18CAP.1/bp8dump/#" | tr '\n' ' ')
echo "#### memcheck bp8_time"
LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh /opt/cuda/current/bin/compute-sanitizer --tool memcheck --print-limit 4 \
  $D/bp8_time 1 $H 2>&1 | grep -E "ERROR SUMMARY|Invalid|sync:" | head -6
for X in c2 c1 c2b5 c1b10; do
  for ny in 1 7; do
    echo "#### memcheck $X NY=$ny"
    LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh /opt/cuda/current/bin/compute-sanitizer --tool memcheck --print-limit 4 \
      $D/dacc_$X $ny $H 2>&1 | grep -E "ERROR SUMMARY|Invalid|sync:" | head -6
  done
done
# pre-registered: J12 arms = c2 plus every variant with isolated total <= 0.95 of c2
ARMS=$(python3 - $D/bp8_time.tsv <<'EOF'
import re, sys
t = [l for l in open(sys.argv[1]) if l.startswith('TOTAL_MS')]
if not t:
    sys.exit(1)
r = dict((m.group(1), float(m.group(2))) for m in re.finditer(r'(\w+) [0-9.]+ \(([0-9.]+) of c2\)', t[0]))
arm = {'c1': 'S5C1', 'c2b5': 'S5C2B5', 'c1b10': 'S5C1B10'}
cand = [arm[k] for k in ('c1', 'c2b5', 'c1b10') if r.get(k, 9) <= 0.95]
seq = ['S5'] + cand
seq = [a + '.1' for a in seq] + [a + '.2' for a in reversed(seq)]
print(','.join(seq) if cand else '')
EOF
)
echo "J12 arms: ${ARMS:-none (no variant <= 0.95 of c2 in isolation)}"
rm -rf $D/J12-N18CAP.1/bp8dump $D/src $D/dacc_c2 $D/dacc_c1 $D/dacc_c2b5 $D/dacc_c1b10 $D/bp8_time
python3 tools/clean_runs.py --apply $D
hdr "I86g build"
bash runs/I86/build_s5.sh "$sha" I86g > runs/I86/build_s5.out 2>&1; echo rc_build=$?
tail -3 runs/I86/build_s5.out
grep -q "I86G_BUILD_PASS" runs/I86/build_s5.out || { hdr "BUILD FAILED"; exit 1; }
hdr "U1: S5 twice (floor), each variant once (maps kept)"
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms S5.1,S5C1.1,S5C2B5.1,S5C1B10.1,S5.2
python3 - <<'EOF'
import json, glob, sys
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/I86/s5-r1/U1-*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'))
ok = set(fs) == {'U1-S5.1', 'U1-S5.2', 'U1-S5C1.1', 'U1-S5C2B5.1', 'U1-S5C1B10.1'} and not any(j.get('problems') for j in fs.values())
print('I86_S5_U1', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
u1=$?
for X in S5.2 S5C1.1 S5C2B5.1 S5C1B10.1; do
  python3 runs/I64/mapcmp.py $D/U1-S5.1 $D/U1-$X --json $D/mapcmp_U1_$X.json > $D/mapcmp_U1_$X.txt; echo rc_m_$X=$?
  python3 runs/I64/posecmp.py $D/U1-S5.1 $D/U1-$X > $D/posecmp_U1_$X.txt 2>&1; echo rc_p_$X=$?
  echo "#### U1 S5.1 vs $X"; grep -v it000 $D/mapcmp_U1_$X.txt | head -8; head -4 $D/posecmp_U1_$X.txt
done
python3 tools/clean_runs.py --apply $D
[[ $u1 == 0 ]] || { hdr "U1 FAILED - J12 skipped"; exit 1; }
[[ -n $ARMS ]] || { hdr "I86_S5_DONE (no J12 candidates)"; exit 0; }
hdr "J12 interleaved: $ARMS"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J12 --arms $ARMS
python3 - <<'EOF'
import json, glob
for f in sorted(glob.glob('runs/I86/s5-r1/J12-S5*/exit.json')):
    j = json.load(open(f)); print(f.split('/')[-2], round(j.get('wall_s', 0), 1), j.get('problems'))
EOF
python3 tools/clean_runs.py --apply $D
du -sh $D
hdr "I86_S5_DONE"
