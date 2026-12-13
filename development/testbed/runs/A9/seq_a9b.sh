#!/bin/bash
# A9 on FIX-TRPV5-50K iteration 1 (CC): the fixture from scratch with --auto_iter_max 1 (it0 + it1), builds/A9 @ 3aa22d60.
# Arms: base (RELION_A9_CC_BATCH=0 = v8), cc (default, FP32 CC GEMM), cctf (RELION_A9_CC_TF32=1); order base cc cctf cctf cc base.
# Per-iteration time from model.star mtimes; poses at it1 compared afterwards; maps deleted at the end.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/A9/trpv5it1; B=$T/builds/A9/bin
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/A9 && sha256sum -c --quiet executables.sha256) || exit 4
grep -q '^3aa22d60' $T/builds/A9/source.sha || exit 5
cat $T/datasets/EMPIAR-10256/subset50k.mrcs > /dev/null
run_arm() { # name env...
  local name=$1; shift; local D=$O/$name
  mkdir -p $D; echo "$*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" EXTRA_FLAGS="--auto_iter_max 1" RELION_BIN=$B OUTDIR=$D/run \
      bash $T/gpu_lock.sh bash $T/fixtures/TRPV5-50K.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  python3 - $D <<'E'
import os, glob, sys
d = sys.argv[1]
fs = sorted(glob.glob(f'{d}/run/run_it0*_half1_model.star')); t = [os.path.getmtime(f) for f in fs]
st = os.path.getmtime(f'{d}/arm_env.txt')
print(os.path.basename(d), 'per-iteration s:', ' '.join(f'it{i}={x:.1f}' for i, x in enumerate([t[0]-st] + [t[i]-t[i-1] for i in range(1, len(t))])), end=' | ')
E
  echo "$(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/run.log | tr '\n' ' ') $(grep -a -h '^A9_CC' $D/run.log | head -2 | tr '\n' ' ')"
}
run_arm base-1 RELION_A9_CC_BATCH=0
run_arm cc-1
run_arm cctf-1 RELION_A9_CC_TF32=1
run_arm cctf-2 RELION_A9_CC_TF32=1
run_arm cc-2
run_arm base-2 RELION_A9_CC_BATCH=0
echo "== it1 pose comparison (all particles; pose/offset columns as written)"
python3 - $O <<'E'
import sys
O = sys.argv[1]
def rd(f):
    hdr, rows, inloop = [], [], False
    for l in open(f):
        s = l.strip()
        if s.startswith('data_particles'): inloop = True; continue
        if inloop and s.startswith('_rln'): hdr.append(s.split()[0]); continue
        if inloop and hdr and s and not s.startswith(('loop_', '#', 'data_')): rows.append(s.split())
    return {k: i for i, k in enumerate(hdr)}, rows
cols = ['_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi', '_rlnOriginXAngst', '_rlnOriginYAngst']
for a, b in [('base-1', 'base-2'), ('cc-1', 'cc-2'), ('base-1', 'cc-1'), ('base-2', 'cc-2'), ('cctf-1', 'cctf-2'), ('base-1', 'cctf-1')]:
    ha, ra = rd(f'{O}/{a}/run/run_it001_data.star'); hb, rb = rd(f'{O}/{b}/run/run_it001_data.star')
    diff = sum(any(x[ha[c]] != y[hb[c]] for c in cols) for x, y in zip(ra, rb))
    print(f'{a} vs {b}: {len(ra)} particles, pose/offset differs for {diff} ({100.0 * diff / max(1, len(ra)):.3f}%)')
E
for p in "base-1 base-2" "base-1 cc-1" "cc-1 cc-2" "base-1 cctf-1"; do set -- $p
  echo -n "$1 vs $2: "; bash $T/runs/A8/cmp_pair.sh 001 $O/$1/run $O/$2/run $O/cmp_$1_$2
done
python3 -c "
import pathlib
for p in pathlib.Path('$O').rglob('*'):
    if p.is_file() and p.suffix in ('.mrc', '.bild'): p.unlink()"
echo SEQ_A9B_DONE
