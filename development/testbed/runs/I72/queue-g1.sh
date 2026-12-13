#!/usr/bin/env bash
# I72-G1 campaign (runs/I72/g1-r1): build, then on the v3 fixture
#   U1 G72C   per-call GPU vs host comparison (outputs = GPU arm)
#   U1, U7: G72HT / G72T  stage timers, host vs GPU producer (worker time per stage; same binary)
#   U7: G72H, G72, G72H, G72  interleaved wall pairs (no diagnostics)
# Then I90 S0b r6 (all arms with RELION_D2C_TEX2=0, see I91).
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
SHA=${1:?pinned sha}
echo "== I72 build $SHA $(date +%T) free=$(df -h /opt | awk 'NR==2{print $4}')"
if [[ -x builds/I72g/bin/relion_refine_mpi && $(cat builds/I72g/source.sha 2>/dev/null) == "$SHA" ]] && (cd builds/I72g && sha256sum -c --quiet executables.sha256); then
  echo "reusing builds/I72g"
else
  rm -rf builds/I72g
  bash runs/I72/build.sh "$SHA" || { echo "I72_BUILD FAIL"; tail -30 builds/I72g/build.log | grep -E "error|Error" | head -20; exit 1; }
fi
L=/tmp/relion-opt-build-or-bench.lock
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/I72/g1-r1 --points U1 --arms G72C; echo rc_check=$?
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/I72/g1-r1 --points U1,U7 --arms G72HT,G72T; echo rc_timers=$?
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/I72/g1-r1 --points U7 --arms G72H.1,G72.1,G72H.2,G72.2; echo rc_pairs=$?
for d in runs/I72/g1-r1/*/; do printf '%s %s\n' "$d" "$(python3 -c "import json,sys;x=json.load(open(sys.argv[1]));print(round(x['wall_s'],1),x['valid'],x.get('i72_gpu_sums'),x.get('i72_gpu_check','')[-1:] if x.get('i72_gpu_check') else '',x['problems'])" $d/exit.json 2>/dev/null)"; done
du -sh runs/I72/g1-r1
echo "== I72_G1_QUEUE_DONE $(date +%T)"
