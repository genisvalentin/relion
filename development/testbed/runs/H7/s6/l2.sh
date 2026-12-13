#!/bin/bash
# H7-S6 qualification step 1 (builds/H7F, same binary): L2 parity of the fiber groups vs the per-particle path.
#   local regimes L4, L5 (fibers active) and G3 (global: fibers inactive, sanity); B from H7B (default 8).
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/H7/s6/l2; B=${B:-H7F}; FB=${H7B:-8}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha) fibers=$FB"
for R in ${REGIMES:-L5 L4 G3}; do
  for arm in base cand; do
    D=$O/$R/$arm; rm -rf $D; mkdir -p $D
    E="RELION_H7_FIBERS=0"; [[ $arm == cand ]] && E="RELION_H7_FIBERS=$FB"
    ( for v in ${!RELION_@}; do unset "$v"; done
      flock /tmp/relion-opt-build-or-bench.lock env $E RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run OPENBLAS_NUM_THREADS=1 \
        timeout 900 bash $T/gpu_lock.sh bash $T/fixtures/regimes/$R.sh > $D/regime.log 2>&1 )
    echo "$R $arm $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/regime.log | tr '\n' ' ') $(grep -a -m1 'H7_STATS' $D/regime.log)"
  done
  A=$O/$R/base/run; C=$O/$R/cand/run
  python3 $T/tools/compare_runs.py $A/run_it001_data.star $C/run_it001_data.star 2>&1 | grep -E "Shift difference|LogLik|Angular|identical|Max|differ" | head -6
  python3 - $A/run_it001_class001.mrc $C/run_it001_class001.mrc <<'E'
import sys, numpy as np
def rd(f):
    with open(f, 'rb') as fh:
        h = np.frombuffer(fh.read(1024), dtype=np.int32); nx, ny, nz = h[0], h[1], h[2]; ext = h[23]
        fh.seek(1024 + ext); return np.frombuffer(fh.read(), dtype=np.float32).reshape(nz, ny, nx)
a, b = rd(sys.argv[1]), rd(sys.argv[2]); d = np.abs(a.astype(np.float64) - b)
print(f'  map max|diff| {d.max():.3e}  rel {d.max()/np.abs(a).max():.3e}  identical voxels {np.mean(d == 0)*100:.2f}%')
E
done
echo S6_L2_DONE
