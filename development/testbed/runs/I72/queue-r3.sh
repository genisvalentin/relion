#!/usr/bin/env bash
# I72 r3: G1 (b37a7a5f rounding fix) + G2 device tail; checks, stage timers, interleaved U1/U7 wall; then I91 parity.
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
rm -rf builds/I72g builds/I72gd
bash runs/I72/build.sh $(git -C src/wt/I72g rev-parse HEAD) || { echo I72_BUILD_FAIL; grep -E " error" builds/I72g/build.log | head; exit 1; }
[[ -x builds/I91/bin/relion_refine_mpi ]] || { rm -rf builds/I91; bash runs/I91/build.sh $(git -C src/wt/I91 rev-parse HEAD) || { echo I91_BUILD_FAIL; grep -E " error" builds/I91/build.log | head; exit 1; }; }
D=runs/I72/g1-r3
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1,U7 --arms G72C,G72DC; echo rc_check=$?
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J12 --arms G72DC; echo rc_check_j12=$?
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1,U7 --arms G72HT,G72T; echo rc_timers=$?
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U7 --arms G72H.1,G72G1.1,G72.1,G72H.2,G72G1.2,G72.2; echo rc_u7=$?
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms G72H.1,G72.1,G72H.2,G72.2; echo rc_u1=$?
for d in $D/*/; do printf '%s %s\n' "$d" "$(python3 -c "import json,sys;x=json.load(open(sys.argv[1]));print(round(x['wall_s'],1),x['valid'],x.get('i72_gpu_check','')[-1:] if x.get('i72_gpu_check') else '',x.get('i72_dev_check','')[-1:] if x.get('i72_dev_check') else '',x['problems'])" $d/exit.json 2>/dev/null)"; done
for d in $D/U1-G72HT $D/U1-G72T $D/U7-G72HT $D/U7-G72T; do echo "== $d"; grep -E "STAGE (getFourierTransformsAndCtfs|  ft: rest|accDoExpectationOneParticle|  ft: mask)" $d/run.log | grep -v "calls 0$" | awk '{$1="";print}' | cut -c1-100; done
P=runs/I91/parity-r1
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $P --points U1 --arms I91R.1,I91.1,I91R.2; echo rc_i91=$?
for X in I91.1 I91R.2; do
  python3 runs/I64/mapcmp.py $P/U1-I91R.1 $P/U1-$X --json $P/mapcmp_U1_$X.json > $P/mapcmp_U1_$X.txt; echo rc_m_$X=$?
  python3 runs/I64/posecmp.py $P/U1-I91R.1 $P/U1-$X > $P/posecmp_U1_$X.txt 2>&1; echo rc_p_$X=$?
  tail -3 $P/posecmp_U1_$X.txt; tail -4 $P/mapcmp_U1_$X.txt
done
for X in I91R.1 I91.1 I91R.2; do echo "$X $(grep -m2 -E 'H8_MEMPROBE' $P/U1-$X/run.log | cut -c1-220 | tr '\n' ' ')"; done
python3 tools/clean_runs.py --apply $P > /dev/null
du -sh $D $P
echo "== I72_R3_DONE $(date +%T)"
