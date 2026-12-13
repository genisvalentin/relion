#!/bin/bash
# FP3 chain: rebuild the fork checkpoints (native trunks, same fixture/build recipe as the campaign trunks,
# whose it003 half maps were deleted testbed-wide on 2026-11-27 06:20), then run arm FP3.
set -u
T=/opt/relion-opt-tools/testbed; H=$T/src/wt/HARNESS/tests; C=$T/runs/D4/fp3
unset GPU_LOCK_ALLOW_BUSY ALLOW_BATTERY
mkdir -p "$C/trunk"
say() { echo "[$(date -u +%FT%TZ)] $*"; }

# ---- native trunk, HA-50K (builds/D4P3g, as runs/D4/pass3c/run_c.sh) ----
if [[ ! -e $C/trunk/ha/run/run_it003_half1_class001.mrc ]]; then
  say "trunk ha start"
  ( export FIXTURE=HA50K.sh POSTPROC=postproc_ha50k.sh ANGPIX=1.31 \
      MASK=$T/datasets/EMPIAR-10097/50k/mask.mrc PROJ=$T/datasets/EMPIAR-10097/50k
    bash $H/d0_fork.sh builds/D4P3g $T/runs/EMPIAR-10097/baseline-50k-r1 $C/trunk "ha:" > $C/trunk_ha.out 2>&1 ) \
    && say "trunk ha done" || { say "trunk ha FAILED"; exit 1; }
fi

# ---- native trunk, RIB-30K ----
if [[ ! -e $C/trunk/rib/run/run_it003_half1_class001.mrc ]]; then
  say "trunk rib start"
  ( export FIXTURE=RIB30K.sh POSTPROC=postproc_rib30k.sh ANGPIX=1.34 \
      MASK=$T/datasets/EMPIAR-10028/30k/mask.mrc PROJ=$T/datasets/EMPIAR-10028/30k
    bash $H/d0_fork.sh builds/D4P3g $T/runs/EMPIAR-10028/baseline-30k-r1 $C/trunk "rib:" > $C/trunk_rib.out 2>&1 ) \
    && say "trunk rib done" || { say "trunk rib FAILED"; exit 1; }
fi

# ---- arm FP3 from the rebuilt it003 checkpoints ----
# BG FP3/FP3-2 were already forked from $C/trunk/bg (2026-11-28T00:12Z); only HA/RIB remain in this pass.
FP3_TRUNKS=$C/trunk bash $C/run_fp3.sh ha:FP3 rib:FP3 || { say "FP3 CHAIN FAILED"; exit 1; }
say "FP3 CHAIN DONE"
