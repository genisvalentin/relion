#!/usr/bin/env bash
# I56 campaign (runs/I56). Same binary builds/I56; arm "off" = RELION_PREP_PRIORITY unset (native path), "on" = 1.
# Phases:
#   parity : L2 G3 L5 RG3 RE2 + noise-mask variants G3noise L5noise, 2 reps per arm, RELION_STAGE_TIMERS=1 in both arms
#   mpi    : L2 G3 under MPI n3 (2 followers sharing the GPU), 1 rep per arm, stage timers
#   l3     : FIX-BG-L3 full auto-refine via HARNESS d0_fork.sh, order off-r1 on-r1 on-r2 off-r2
#   rib    : FIX-RIB-30K once per arm (only if BG gain >= spread; decided by the operator)
set -euo pipefail
T=/opt/relion-opt-tools/testbed; W=$(realpath "$(dirname "${BASH_SOURCE[0]}")"); O=$T/runs/I56
RUN=$W/a2_runs.sh; H=$T/src/wt/HARNESS/tests
BG_REF=$T/runs/INT3/verify-default-1/default/run
for ph in "$@"; do case $ph in
parity)
  bash $RUN $O/parity "G3 L5 RG3 RE2 $W/regimes/G3noise.sh $W/regimes/L5noise.sh" 2 \
    off@builds/I56:RELION_STAGE_TIMERS=1 on@builds/I56:RELION_PREP_PRIORITY=1,RELION_STAGE_TIMERS=1 ;;
mpi)
  MPI=1 bash $RUN $O/mpi "G3 L5" 1 off@builds/I56:RELION_STAGE_TIMERS=1 on@builds/I56:RELION_PREP_PRIORITY=1,RELION_STAGE_TIMERS=1 ;;
l3)
  # 2x2 same-binary layout x code test (user): {j4, j8} x {RELION_PREP_PRIORITY unset, =1}, 2 runs per cell,
  # round 1 A B C D, round 2 D C B A. j8 is a layout/setup effect, reported separately from the I56 code effect.
  bash $W/i56_l3_layout.sh builds/I56 $BG_REF $O/l3 \
    j4off-r1:4: j4on-r1:4:RELION_PREP_PRIORITY=1 j8off-r1:8: j8on-r1:8:RELION_PREP_PRIORITY=1 \
    j8on-r2:8:RELION_PREP_PRIORITY=1 j8off-r2:8: j4on-r2:4:RELION_PREP_PRIORITY=1 j4off-r2:4: ;;
rib)
  export FIXTURE=RIB30K.sh POSTPROC=postproc_rib30k.sh ANGPIX=1.34 MASK=$T/datasets/EMPIAR-10028/30k/mask.mrc
  for a in off:  on:RELION_PREP_PRIORITY=1; do bash $H/d0_fork.sh builds/I56 $T/runs/EMPIAR-10028/baseline-30k-r1 $O/rib "$a"; done ;;
*) echo "unknown phase $ph" >&2; exit 2 ;;
esac; done
