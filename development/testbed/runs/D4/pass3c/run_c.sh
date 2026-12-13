#!/bin/bash
# D4 pass 3c: delayed-onset campaign on HA-50K and RIB-30K with builds/D4P3g (8f58e4d8).
# Per specimen: native trunk (d0_fork.sh, no RELION_D4_*) -> no-intervention --continue from it003 (parity) ->
# [stop if schedule differs] -> pass 3 from update 4 global-only (p3g) -> global+local (p3f).
# Locks: d0_fork.sh and d4p3_fork.sh take the bench lock + gpu_lock.sh themselves. Usage: run_c.sh ha rib
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4P3/tests; H=$T/src/wt/HARNESS/tests; B=builds/D4P3g
CF="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0"
sched() { python3 -c "import json,sys; t=json.load(open(sys.argv[1])); print(''.join(str(r['healpix_order']) for r in t[1:]))" "$1"; }
for sp in "$@"; do
  case $sp in
    ha)  export FIXTURE=HA50K.sh POSTPROC=postproc_ha50k.sh ANGPIX=1.31 MASK=$T/datasets/EMPIAR-10097/50k/mask.mrc \
                PROJ=$T/datasets/EMPIAR-10097/50k; REF=$T/runs/EMPIAR-10097/baseline-50k-r1 ;;
    rib) export FIXTURE=RIB30K.sh POSTPROC=postproc_rib30k.sh ANGPIX=1.34 MASK=$T/datasets/EMPIAR-10028/30k/mask.mrc \
                PROJ=$T/datasets/EMPIAR-10028/30k; REF=$T/runs/EMPIAR-10028/baseline-30k-r1 ;;
  esac
  export CONT_FLAGS="$CF"
  C=$T/runs/D4/pass3c/$sp; mkdir -p $C
  echo "[$(date -u +%FT%TZ)] $sp trunk"
  bash $H/d0_fork.sh $B $REF $C "trunk:" > $C/trunk.out 2>&1 || { echo "$sp TRUNK FAILED"; continue; }
  echo "[$(date -u +%FT%TZ)] $sp cont"
  bash $S/d4p3_fork.sh $B $C/trunk 3 $C/cont $REF "" > $C/cont.out 2>&1 || { echo "$sp CONT FAILED"; continue; }
  st=$(sched $C/trunk/inventory/trajectory.json); sc=$(sched $C/cont/inventory/trajectory.json)
  echo "$sp trunk=$st cont=$sc" | tee $C/parity_schedule.txt
  if [[ $st != "$sc" ]]; then echo "$sp PARITY_SCHEDULE_MISMATCH - stop for this specimen"; continue; fi
  echo "[$(date -u +%FT%TZ)] $sp p3g"
  bash $S/d4p3_fork.sh $B $C/trunk 3 $C/p3g $REF "RELION_D4_PASS3=1,RELION_D4_PASS3_FROM=4,RELION_D4_PASS3_LOCAL=0" > $C/p3g.out 2>&1 || echo "$sp P3G FAILED"
  echo "[$(date -u +%FT%TZ)] $sp p3f"
  bash $S/d4p3_fork.sh $B $C/trunk 3 $C/p3f $REF "RELION_D4_PASS3=1,RELION_D4_PASS3_FROM=4" > $C/p3f.out 2>&1 || echo "$sp P3F FAILED"
done
echo "[$(date -u +%FT%TZ)] CHAIN_DONE"
