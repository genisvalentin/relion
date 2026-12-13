#!/usr/bin/env bash
# I95 debug probe: build the given wp/I95 commit as builds/$2 and run 1 iteration of FIX-RIB-CLS on the GPU with
# RELION_I95_DEBUG=6 (pass results of the first particles) plus a CPU control; per-particle comparison of it1.
set -uo pipefail
T=/opt/relion-opt-tools/testbed; cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
SHA=$1; B=$2; D=$T/runs/I95/$3; [[ ! -e $D ]] || exit 2; mkdir -p "$D"
if [[ ! -x builds/$B/bin/relion_refine_mpi ]]; then
  WT=I95 bash runs/INT21/build.sh "$SHA" "$B" > "$D/build.out" 2>&1 || { grep -a "error" "$D/build.out" | head -20; exit 4; }
fi
run() { local n=$1; shift
  flock -x /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/$n ITER=${ITER:-1} \
    ./gpu_lock.sh bash fixtures/RIBCLS.sh > "$D/$n.log" 2>&1
  echo "$n $(grep -ah 'WALL_SECONDS\|EXIT_CODE' $D/$n.log | tr '\n' ' ')"
}
run G RELION_MSTEP_TIMERS=1 RELION_I95_SKIPALIGN_GPU=1 RELION_I95_DEBUG=${DBG:-4} GPU_FLAGS="--gpu 0"
grep -a "I95_DEBUG\|ERROR\|error" "$D/G.log" | head -40
if [[ -d runs/I95/q2/C1 && ${ITER:-1} -le 2 ]]; then python3 runs/I95/cls_partcmp.py runs/I95/q2/C1 "$D/G" 1; fi
rm -f "$D"/G/*.mrc
