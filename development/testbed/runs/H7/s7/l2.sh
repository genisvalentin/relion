#!/bin/bash
# H7-S7 L2 parity (BASE_E/CAND_E override the arms; default = slice a) (same binary builds/H7S7): base = original paths (RELION_H7_S7_ASSIGN=0, _RESIZE=0, _DOT=0),
# cand = fast paths with the bitwise check modes on (RELION_H7_S7_RESIZE=2 and RELION_H7_S7_DOT=2 run both versions on
# every call and abort on any difference). Regimes: L5 (local), G3 (global), RE2 (broad global). Outputs compared with
# runs/H7/s6/pose_ident.py (exact per-column comparison of run_it001_data.star).
set -u
T=/opt/relion-opt-tools/testbed; O=${O:-$T/runs/H7/s7/l2}; B=${B:-H7S7}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha)"
for R in ${REGIMES:-L5 G3 RE2}; do
  for arm in base cand; do
    D=$O/$R/$arm; rm -rf $D; mkdir -p $D
    E=${BASE_E:-"RELION_H7_S7_ASSIGN=0 RELION_H7_S7_RESIZE=0 RELION_H7_S7_DOT=0"}
    [[ $arm == cand ]] && E=${CAND_E:-"RELION_H7_S7_RESIZE=2 RELION_H7_S7_DOT=2"}
    ( for v in ${!RELION_@}; do unset "$v"; done
      flock /tmp/relion-opt-build-or-bench.lock env $E RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run OPENBLAS_NUM_THREADS=1 \
        timeout 1500 bash $T/gpu_lock.sh bash $T/fixtures/regimes/$R.sh > $D/regime.log 2>&1 )
    echo "$R $arm $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/regime.log | tr '\n' ' ') $(grep -a -m1 -E 'H7_S7|ERROR' $D/regime.log)"
  done
  python3 $T/runs/H7/s6/pose_ident.py $O/$R/base/run/run_it001_data.star $O/$R/cand/run/run_it001_data.star
done
bash $T/tools/clean_run.sh $(for R in ${REGIMES:-L5 G3 RE2}; do echo $O/$R/base $O/$R/cand; done) > /dev/null
echo S7_L2_DONE
