#!/usr/bin/env bash
# I95 probes on FIX-RIB-CLS (fixtures/RIBCLS.sh, CPU: --skip_align disables accelerators), 2 iterations each:
#  NAT  pristine upstream master (builds/NAT-master)          F    opt/int23 + S1 fix (builds/I93i), MSTEP timers
#  FC   I93i with RELION_I93_INITOVL=2 (bitwise check of the overlapped initial low-pass; exercises the fix)
#  F0   I93i with RELION_I93_INITOVL=0 (serial): model STARs vs FC/F compared for identical sigma2/Iref
set -uo pipefail
T=/opt/relion-opt-tools/testbed; cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
D=$T/runs/I95/p2; [[ ! -e $D ]] || exit 2; mkdir -p "$D"
run() { local n=$1 b=$2; shift 2
  flock -x /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$b/bin OUTDIR=$D/$n ITER=2 \
    bash fixtures/RIBCLS.sh > "$D/$n.log" 2>&1
  echo "P2 $n $(grep -h 'WALL_SECONDS\|EXIT_CODE' $D/$n.log | tr '\n' ' ') $(grep -h 'I93: rank 1 overlapped' $D/$n.log | cut -c1-120)"
  ls -la --time-style=+%s "$D/$n"/run_it00*_optimiser.star | awk '{print "  " $6, $7}'
}
run NAT NAT-master
run F  I93i RELION_MSTEP_TIMERS=1
run FC I93i RELION_I93_INITOVL=2
run F0 I93i RELION_I93_INITOVL=0
for n in F FC; do
  for f in run_it000_model.star run_it001_model.star run_it002_model.star; do
    cmp -s "$D/F0/$f" "$D/$n/$f" && echo "SAME $n/$f" || echo "DIFF $n/$f"
  done
done
grep -h "MSTEP rank=[012] " "$D/F.log" | grep -E " I: | it: | E: | M: | W: " | sort -k4 -t: | cut -c1-110
echo P2_DONE
