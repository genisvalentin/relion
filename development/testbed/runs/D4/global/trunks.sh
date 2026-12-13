#!/bin/bash
# D4 global-only campaign: same-session native trunks (label native-trunk3), copied from the trunk part of
# runs/D4/fp3/chain.sh. Rebuilds the it003 fork checkpoints used by the GO/GOF arms from the delivered
# checkpoints with builds/D4P3g (unchanged native build) and the original fixture/postproc recipe:
#   HA-50K : fixtures/HA50K.sh  + postproc_ha50k.sh, ANGPIX=1.31, EMPIAR-10097/50k mask+proj
#   RIB-30K: fixtures/RIB30K.sh + postproc_rib30k.sh, ANGPIX=1.34, EMPIAR-10028/30k mask+proj
# Output: runs/D4/global/trunk/{ha,rib}/run (native, uninterrupted, 16 / 28 updates), scored vs the
# delivered baselines into runs/D4/global/trunk/summary.md.
set -u
T=/opt/relion-opt-tools/testbed; H=$T/src/wt/HARNESS/tests; C=$T/runs/D4/global/trunk
unset GPU_LOCK_ALLOW_BUSY ALLOW_BATTERY
mkdir -p "$C"
say() { echo "[$(date -u +%FT%TZ)] $*"; }
[[ -f $C/summary.md ]] || printf '| run | updates | schedule | wall | fsc0143 | fsc05 | mean_fsc_60_120 | d0143 | d05 | dmean | gate0.10 | gate_strict |\n|---|---|---|---|---|---|---|---|---|---|---|---|\n' > $C/summary.md
echo "label native-trunk3; build builds/D4P3g $(cat $T/builds/D4P3g/source.sha); fixture HA50K/Rib30K; date $(date -u +%FT%TZ)" > $C/native-trunk3.txt

# ---- native trunk, HA-50K (builds/D4P3g, as runs/D4/fp3/chain.sh) ----
if [[ ! -e $C/ha/run/run_it003_half1_class001.mrc ]]; then
  say "trunk ha start"
  ( export FIXTURE=HA50K.sh POSTPROC=postproc_ha50k.sh ANGPIX=1.31 \
      MASK=$T/datasets/EMPIAR-10097/50k/mask.mrc PROJ=$T/datasets/EMPIAR-10097/50k
    bash $H/d0_fork.sh builds/D4P3g $T/runs/EMPIAR-10097/baseline-50k-r1 $C "ha:" > $C/trunk_ha.out 2>&1 ) \
    && say "trunk ha done" || { say "trunk ha FAILED"; exit 1; }
fi

# ---- native trunk, RIB-30K ----
if [[ ! -e $C/rib/run/run_it003_half1_class001.mrc ]]; then
  say "trunk rib start"
  ( export FIXTURE=RIB30K.sh POSTPROC=postproc_rib30k.sh ANGPIX=1.34 \
      MASK=$T/datasets/EMPIAR-10028/30k/mask.mrc PROJ=$T/datasets/EMPIAR-10028/30k
    bash $H/d0_fork.sh builds/D4P3g $T/runs/EMPIAR-10028/baseline-30k-r1 $C "rib:" > $C/trunk_rib.out 2>&1 ) \
    && say "trunk rib done" || { say "trunk rib FAILED"; exit 1; }
fi

say "TRUNKS DONE (native-trunk3)"
