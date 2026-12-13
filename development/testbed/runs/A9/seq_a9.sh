#!/bin/bash
# A9-beta (CC iteration through the A2 batched GEMMs) on builds/A9 (= relion-opt-v8 + 3aa22d60). Same binary, env arms:
#   base = RELION_A9_CC_BATCH=0 (v8: production per-particle CC kernel)   cc = default (FP32 CC GEMM)
#   cctf = RELION_A9_CC_TF32=1 (TF32 cross term for the CC GEMM: the "TF32 is what --firstiter_cc turns off" arm)
# 1 L2 CC parity + E-step (G3 RG3 RE2 with --firstiter_cc, 2 reps interleaved)
# 2 FIX-TRPV5-50K iteration 1 (CC) replays from the A8 trunk's it000 checkpoint: base cc cctf cctf cc base (maps kept)
# 3 pose/score comparison of the it1 replays (after all timed work)
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/A9; B=$T/builds/A9; TR=$T/runs/A8/trpv5/trunk
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $B && sha256sum -c --quiet executables.sha256) || exit 4
grep -q '^3aa22d60' $B/source.sha || { echo "unexpected source $(cat $B/source.sha)"; exit 5; }
[[ -f $TR/run/run_it000_half1_class001.mrc && -f $TR/run/run_it000_optimiser.star ]] || { echo "trunk it000 missing"; exit 6; }

echo "== 1 L2 CC parity"
EXTRA_FLAGS="--firstiter_cc" bash $T/runs/A0/parity/a2_runs.sh $O/parity "G3 RG3 RE2" 2 \
  base@builds/A9:RELION_A9_CC_BATCH=0 cc@builds/A9 cctf@builds/A9:RELION_A9_CC_TF32=1 > $O/parity.out 2>&1
cat $O/parity/results.tsv
grep -a -h '^A9_CC' $O/parity/G3/*/rep1/regime.log

echo "== 2 TRPV5 it1 (CC) replays"
cat $T/datasets/EMPIAR-10256/subset50k.mrcs > /dev/null
cd $T/runs/TRPV5P
for a in base-1 cc-1 cctf-1 cctf-2 cc-2 base-2; do
  case $a in base-*) e="RELION_A9_CC_BATCH=0";; cc-*) e="";; cctf-*) e="RELION_A9_CC_TF32=1";; esac
  echo -n "it1 $a: "; TRUNK=$TR CKPT=0 FINAL=0 KEEP=1 bash replay.sh $O/trpv5/it1/$a A9 plain $e
  grep -a -h -E '^A9_CC|^A2_STATS' $O/trpv5/it1/$a/run.log | cut -c1-160 | head -2
done

echo "== 3 compare it1 outputs"
C=$O/trpv5/it1
for p in "base-1 base-2" "cc-1 cc-2" "base-1 cc-1" "base-2 cc-2" "base-1 cctf-1" "cc-1 cctf-1"; do set -- $p
  echo "-- $1 vs $2"
  python3 -B $T/tools/compare_runs.py --sym C1 --json $C/cmp_$1_$2.json $C/$1/run_it001_data.star $C/$2/run_it001_data.star 2>&1 | grep -a -E "Angular|angdist|Shift|LogLikeli|MaxValue|particles" | head -8
done
python3 - $C <<'E'
import sys, os
C = sys.argv[1]
def rd(f):
    hdr, rows, inloop = [], [], False
    for l in open(f):
        s = l.strip()
        if s.startswith('data_particles'): inloop = True; continue
        if inloop and s.startswith('_rln'): hdr.append(s.split()[0]); continue
        if inloop and hdr and s and not s.startswith(('loop_', '#', 'data_')): rows.append(s.split())
    return hdr, rows
for a, b in [('base-1', 'base-2'), ('base-1', 'cc-1'), ('cc-1', 'cc-2'), ('base-1', 'cctf-1')]:
    ha, ra = rd(f'{C}/{a}/run_it001_data.star'); hb, rb = rd(f'{C}/{b}/run_it001_data.star')
    ia = {k: i for i, k in enumerate(ha)}; ib = {k: i for i, k in enumerate(hb)}
    cols = ['_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi', '_rlnOriginXAngst', '_rlnOriginYAngst']
    diff = sum(any(x[ia[c]] != y[ib[c]] for c in cols) for x, y in zip(ra, rb))
    print(f'{a} vs {b}: {len(ra)} particles, pose/offset columns differ for {diff} ({100.0*diff/max(1,len(ra)):.2f}%)')
E
echo SEQ_A9_DONE
