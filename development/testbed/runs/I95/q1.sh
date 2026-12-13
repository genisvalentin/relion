#!/usr/bin/env bash
# I95 q1: build wp/I95 (RELION_I95_SKIPALIGN_GPU switch) and probe the stock CUDA pipeline on FIX-RIB-CLS, 2 iterations:
#  G1  RELION_I95_SKIPALIGN_GPU=1 --gpu 0, MSTEP timers;  C1  same build, switch off (CPU path, must equal opt/int24 behaviour)
set -uo pipefail
T=/opt/relion-opt-tools/testbed; cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
D=$T/runs/I95/q1; [[ ! -e $D ]] || exit 2; mkdir -p "$D"
SHA=$(git -C src/wt/I95 rev-parse HEAD)
WT=I95 bash runs/INT21/build.sh "$SHA" I95a > "$D/build.out" 2>&1 || { tail -30 "$D/build.out"; exit 4; }
tail -1 "$D/build.out"
run() { local n=$1; shift
  flock -x /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/I95a/bin OUTDIR=$D/$n ITER=2 \
    ./gpu_lock.sh bash fixtures/RIBCLS.sh > "$D/$n.log" 2>&1
  echo "Q1 $n $(grep -ah 'WALL_SECONDS\|EXIT_CODE' $D/$n.log | tr '\n' ' ') $(grep -ah 'I95:' $D/$n.log | head -1 | cut -c1-80)"
  python3 - "$D/$n" <<'PY'
import pathlib, sys
d = pathlib.Path(sys.argv[1]); t = sorted((p.name, p.stat().st_mtime) for p in d.glob('run_it*_optimiser.star'))
print('   per-iteration', [round(t[i][1] - t[i-1][1], 1) for i in range(1, len(t))])
PY
}
run G1 RELION_I95_SKIPALIGN_GPU=1 RELION_MSTEP_TIMERS=1 GPU_FLAGS="--gpu 0"
grep -a "error\|ERROR\|Segmentation\|signal" "$D/G1.log" | head -5
grep -ah "MSTEP rank=1 " "$D/G1.log" | grep -E " it: | E: | M: " | cut -c1-110 | head -30
run C1 RELION_MSTEP_TIMERS=1
for n in G1 C1; do
  for k in 1 2; do python3 - "$D/$n/run_it00${k}_model.star" <<'PY'
import sys
L = open(sys.argv[1]).read().split('\n'); i = L.index('data_model_classes')
rows = [l.split() for l in L[i:i+40] if l.strip().startswith(sys.argv[1].rsplit('/',1)[0]) or ('class00' in l and '.mrc' in l)]
print('  ', sys.argv[1].split('/')[-2], sys.argv[1][-20:], [(r[1], r[2]) for r in rows])
PY
  done
done
echo Q1_DONE
