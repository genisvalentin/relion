#!/usr/bin/env bash
# I94 q1: build wp/I94 slice 1 (builds/I94a) and run the L2-MBSMOKE first update (runs/I66/l3.py --updates 1):
#  CHK  RELION_I94_FSC=2 (followers' transforms + I78 path from the files, bitwise curve comparison), MSTEP timers
#  ON   default (I94 on), MSTEP timers         OFF  RELION_I94_FSC=0 (the opt/int24 path), MSTEP timers
set -uo pipefail
T=/opt/relion-opt-tools/testbed; cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
D=$T/runs/I94/q1; [[ ! -e $D ]] || exit 2; mkdir -p "$D"
SHA=$(git -C src/wt/I94 rev-parse HEAD)
WT=I94 bash runs/INT21/build.sh "$SHA" I94a > "$D/build.out" 2>&1 || { grep -a "error" "$D/build.out" | head -20; exit 4; }
tail -1 "$D/build.out"
arm() { local n=$1; shift
  ./gpu_lock.sh python3 -u runs/I66/l3.py "$D/$n" --build I94a --env RELION_MSTEP_TIMERS=1 "$@" > "$D/$n.out" 2>&1
  echo "ARM $n rc=$? $(tail -1 $D/$n.out)"
  grep -a "I94_CHECK\|I78_CHECK" "$D/$n/run.log" 2>/dev/null | head -8
  grep -a "MSTEP rank=[012] fsc\|MSTEP rank=[012] it: unreg" "$D/$n/run.log" | cut -c1-105
}
arm CHK --env RELION_I94_FSC=2
arm ON
arm OFF --env RELION_I94_FSC=0
for n in CHK ON OFF; do rm -f "$D/$n"/run/*.mrc "$D/$n"/*.mrc 2>/dev/null; done
python3 tools/clean_runs.py --apply "$D" | tail -1
echo I94_Q1_DONE
