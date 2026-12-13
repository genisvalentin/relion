#!/usr/bin/env bash
# I72 r4: G2 with the cached mask geometry (4d1fbe91). Device-tail check at U1/U7, then interleaved U7 and U1 wall:
# host (G72H), G1 only (G72G1), G1 + G2 (G72), two each. Outputs swept after the summary.
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
rm -rf builds/I72g
bash runs/I72/build.sh $(git -C src/wt/I72g rev-parse HEAD) || { echo I72_BUILD_FAIL; grep -E " error" builds/I72g/build.log | head; exit 1; }
D=runs/I72/g2-r4
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1,U7 --arms G72DC; echo rc_check=$?
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U7 --arms G72H.1,G72G1.1,G72.1,G72H.2,G72G1.2,G72.2; echo rc_u7=$?
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms G72H.1,G72G1.1,G72.1,G72H.2,G72G1.2,G72.2; echo rc_u1=$?
for d in $D/*/; do printf '%s %s\n' "$d" "$(python3 -c "import json,sys;x=json.load(open(sys.argv[1]));print(round(x['wall_s'],1),x['valid'],x.get('i72_dev_check','')[-1:] if x.get('i72_dev_check') else '',x['problems'])" $d/exit.json 2>/dev/null)"; done
python3 tools/clean_runs.py --apply $D > /dev/null
du -sh $D
echo "== I72_R4_DONE $(date +%T)"
