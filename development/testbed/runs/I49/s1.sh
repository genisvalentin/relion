#!/bin/bash
# I49-S1 qualification (builds/I49 @ wp/I49-mstep): same-binary on/off.
#  1. L2 G3 and RE2 (non-MPI relion_refine, one iteration incl. M-step): RELION_I49_RECON=0 vs default; poses + map.
#  2. FIX-BG-L3 ABBA: off (RELION_I49_RECON=0 RELION_I49_MASKCACHE=0), on, on, off; gates vs off-1 and pinned v1.
#  3. One untimed timers arm (default + RELION_MSTEP_TIMERS=1) for the serial-phase split.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/I49/s1; B=I49
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
if [[ ${SKIP_BUILD:-0} != 1 ]]; then
  bash $T/runs/X10/wp/build_wp.sh I49 > $O/build.out 2>&1; tail -1 $O/build.out
  grep -q BUILD_OK $O/build.out || { echo BUILD_FAILED; grep -m5 -i " error" $T/builds/I49/build.log; exit 2; }
fi
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "== L2 parity"
for R in G3 RE2; do
  for arm in off on; do
    D=$O/l2/$R/$arm; rm -rf $D; mkdir -p $D
    E=""; [[ $arm == off ]] && E="RELION_I49_RECON=0 RELION_I49_MASKCACHE=0"
    ( for v in ${!RELION_@}; do unset "$v"; done
      flock /tmp/relion-opt-build-or-bench.lock env $E RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run OPENBLAS_NUM_THREADS=1 \
        bash $T/gpu_lock.sh bash $T/fixtures/regimes/$R.sh > $D/regime.log 2>&1 )
    echo "$R $arm $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/regime.log | tr '\n' ' ')"
  done
  A=$O/l2/$R/off/run; Bn=$O/l2/$R/on/run
  python3 $T/tools/compare_runs.py $A/run_it001_data.star $Bn/run_it001_data.star --mapA $A/run_it001_class001.mrc --mapB $Bn/run_it001_class001.mrc 2>&1 | grep -E -i "angular|shift|map|fsc|differ|LogLik" | head -8
  python3 - $A/run_it001_class001.mrc $Bn/run_it001_class001.mrc <<'E'
import sys, numpy as np
def rd(f):
    with open(f, 'rb') as fh:
        h = np.frombuffer(fh.read(1024), dtype=np.int32); nx, ny, nz, mode = h[0], h[1], h[2], h[3]; ext = h[23]
        fh.seek(1024 + ext); return np.frombuffer(fh.read(), dtype=np.float32 if mode == 2 else np.float64).reshape(nz, ny, nx)
a, b = rd(sys.argv[1]), rd(sys.argv[2]); d = np.abs(a.astype(np.float64) - b)
print(f'  map max|diff| {d.max():.3e}  max|map| {np.abs(a).max():.3e}  rel {d.max()/np.abs(a).max():.3e}  identical voxels {np.mean(d == 0)*100:.2f}%')
E
done
echo "== BG L3 ABBA"
run_arm() { # name env...
  local name=$1; shift; local D=$O/bg/$name
  rm -rf $D; mkdir -p $D; echo "$B $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star') fallbacks=$(grep -a -c '^I49' $D/run.log) ac=$(awk -F, 'NR>1 {print $2}' $D/runmon.csv | sort -u | tr '\n' ' ')"
}
run_arm warm  RELION_I49_RECON=0 RELION_I49_MASKCACHE=0
run_arm off-1 RELION_I49_RECON=0 RELION_I49_MASKCACHE=0
run_arm on-1  RELION_I49_DUMMY=1
run_arm on-2  RELION_I49_DUMMY=1
run_arm off-2 RELION_I49_RECON=0 RELION_I49_MASKCACHE=0
run_arm tim   RELION_MSTEP_TIMERS=1
for a in off-1 on-1 on-2 off-2; do bash $T/tools/postproc.sh $O/bg/$a/run > /dev/null 2>&1; done
echo "gate vs session off-1:"; python3 $T/tools/fsc_metrics.py --gate $O/bg/off-1/run $O/bg/on-1/run $O/bg/on-2/run $O/bg/off-2/run
echo "gate vs pinned v1 baseline:"; python3 $T/tools/fsc_metrics.py --gate $T/runs/L3/baseline_pad1 $O/bg/on-1/run $O/bg/on-2/run
echo "== serial-phase timers (tim arm, rank 1)"
grep -a "^MSTEP rank=1" $O/bg/tim/run.log | sed 's/^MSTEP rank=1 //'
bash $T/tools/clean_run.sh $O/bg/* $O/l2/*/* > /dev/null
echo I49_S1_DONE
