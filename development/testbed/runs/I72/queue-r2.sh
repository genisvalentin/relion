#!/usr/bin/env bash
# I72-G1 r2 (fixed rounding, b37a7a5f) checks + I91 parity. Bench lock per step; owner session only.
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
rm -rf builds/I72g builds/I72gd
bash runs/I72/build.sh $(git -C src/wt/I72g rev-parse HEAD) || { echo I72_BUILD_FAIL; grep -E " error" builds/I72g/build.log | head; exit 1; }
rm -rf builds/I91
bash runs/I91/build.sh $(git -C src/wt/I91 rev-parse HEAD) || { echo I91_BUILD_FAIL; grep -E " error" builds/I91/build.log | head; exit 1; }
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/I72/g1-r2 --points U1,U7,J12 --arms G72C; echo rc_check=$?
for p in U1 U7 J12; do echo "$p $(grep -h 'I72_GPU_CHECK' runs/I72/g1-r2/$p-G72C/run.log | tail -2 | tr '\n' ' ')"; done
D=runs/I91/parity-r1
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms I91R.1,I91.1,I91R.2; echo rc_i91=$?
for X in I91.1 I91R.2; do
  python3 runs/I64/mapcmp.py $D/U1-I91R.1 $D/U1-$X --json $D/mapcmp_U1_$X.json > $D/mapcmp_U1_$X.txt; echo rc_m_$X=$?
  python3 runs/I64/posecmp.py $D/U1-I91R.1 $D/U1-$X > $D/posecmp_U1_$X.txt 2>&1; echo rc_p_$X=$?
  tail -3 $D/posecmp_U1_$X.txt; tail -4 $D/mapcmp_U1_$X.txt
done
for X in I91R.1 I91.1 I91R.2; do echo "$X $(grep -m3 -E 'H8_MEMPROBE|memprobe' $D/U1-$X/run.log | cut -c1-200 | tr '\n' ' ')"; done
python3 tools/clean_runs.py --apply $D
du -sh runs/I72/g1-r2 $D
echo "== I72_R2_I91_QUEUE_DONE $(date +%T)"
