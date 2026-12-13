#!/bin/bash
# D4 M2/MG2 campaign: --continue forks from the native trunk's it003 with builds/D4M2 (50401370), timed, uninstrumented.
#   M2 : CONT_FLAGS += --auto_resol_angles --auto_ignore_angles, RELION_D4_MOVER2=1
#   MG2: M2 + RELION_D4_PASS3=1 RELION_D4_PASS3_FROM=4 RELION_D4_PASS3_GATE=resol
# Locks: d4p3_fork.sh (wp/D4-mover2) takes the bench lock + gpu_lock.sh itself (GPU_LOCK_ALLOW_BUSY unset),
# and SCORE_LOCK=1 holds the bench lock during scoring/postprocessing.
# Usage: run_m2.sh sp:ARM[-N] ...   e.g. run_m2.sh bg:M2 bg:MG2 bg:M2-2 bg:MG2-2
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M2/tests; B=builds/D4M2; O=$T/runs/D4/m2
export SCORE_LOCK=1
AUTO="--auto_resol_angles --auto_ignore_angles"
for job in "$@"; do
  sp=${job%%:*}; name=${job#*:}; arm=${name%%-*}
  ( unset FIXTURE POSTPROC ANGPIX MASK PROJ CONT_FLAGS
    case $sp in
      bg)  TR=$T/runs/D4/pass3b/bg2/trunk; REF=$T/runs/INT3/verify-default-1/default/run
           export CONT_FLAGS="--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0 $AUTO" ;;
      ha)  export FIXTURE=HA50K.sh POSTPROC=postproc_ha50k.sh ANGPIX=1.31 MASK=$T/datasets/EMPIAR-10097/50k/mask.mrc PROJ=$T/datasets/EMPIAR-10097/50k
           TR=$T/runs/D4/pass3c/ha/trunk; REF=$T/runs/EMPIAR-10097/baseline-50k-r1
           export CONT_FLAGS="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0 $AUTO" ;;
      rib) export FIXTURE=RIB30K.sh POSTPROC=postproc_rib30k.sh ANGPIX=1.34 MASK=$T/datasets/EMPIAR-10028/30k/mask.mrc PROJ=$T/datasets/EMPIAR-10028/30k
           TR=$T/runs/D4/pass3c/rib/trunk; REF=$T/runs/EMPIAR-10028/baseline-30k-r1
           export CONT_FLAGS="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0 $AUTO" ;;
      *) echo "bad specimen $sp"; exit 1 ;;
    esac
    case $arm in
      M2)  envs="RELION_D4_MOVER2=1" ;;
      MG2) envs="RELION_D4_MOVER2=1,RELION_D4_PASS3=1,RELION_D4_PASS3_FROM=4,RELION_D4_PASS3_GATE=resol" ;;
      *) echo "bad arm $arm"; exit 1 ;;
    esac
    mkdir -p "$O/$sp"
    echo "[$(date -u +%FT%TZ)] start $sp/$name envs=[$envs] flags=[$CONT_FLAGS]"
    bash "$S/d4p3_fork.sh" "$B" "$TR" 3 "$O/$sp/$name" "$REF" "$envs" > "$O/$sp/$name.out" 2>&1 \
      && echo "[$(date -u +%FT%TZ)] done $sp/$name" \
      || echo "[$(date -u +%FT%TZ)] ARM $sp/$name FAILED"
  )
done
echo "[$(date -u +%FT%TZ)] CHAIN_DONE"
