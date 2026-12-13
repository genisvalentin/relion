#!/bin/bash
# D4 pass ladder campaign (builds/D4L 274fc274). Forks via d4p3_fork.sh (both locks, AC guard, runmon, SCORE_LOCK).
#   sp:PLF[-N] : ladder + --auto_resol_angles --auto_ignore_angles, --continue from the specimen trunk it003
#   sp:PL[-N]  : ladder only, from trunk it003
#   bg:R5 / bg:R7 : restart checks: ladder + flags, --continue from bg/PLF-v it005 (stage S3) / it007 (stage S4)
# Usage: run_ladder2.sh sp:ARM ...   e.g. run_ladder2.sh ha:PLF rib:PLF bg:R5 bg:R7 bg:PLF-2
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M2/tests; B=builds/${BUILD:-D4L}; O=$T/runs/D4/ladder
export SCORE_LOCK=1
AUTO="--auto_resol_angles --auto_ignore_angles"
for job in "$@"; do
  sp=${job%%:*}; name=${job#*:}; arm=${name%%-*}
  ( unset FIXTURE POSTPROC ANGPIX MASK PROJ CONT_FLAGS ALLOW_BATTERY
    case $sp in
      bg)  TR_BASE=$T/runs/D4/pass3b/bg2/trunk; REF=$T/runs/INT3/verify-default-1/default/run
           BASE="--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0" ;;
      ha)  export FIXTURE=HA50K.sh POSTPROC=postproc_ha50k.sh ANGPIX=1.31 MASK=$T/datasets/EMPIAR-10097/50k/mask.mrc PROJ=$T/datasets/EMPIAR-10097/50k
           TR_BASE=$T/runs/D4/pass3c/ha/trunk; REF=$T/runs/EMPIAR-10097/baseline-50k-r1
           BASE="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0" ;;
      rib) export FIXTURE=RIB30K.sh POSTPROC=postproc_rib30k.sh ANGPIX=1.34 MASK=$T/datasets/EMPIAR-10028/30k/mask.mrc PROJ=$T/datasets/EMPIAR-10028/30k
           TR_BASE=$T/runs/D4/pass3c/rib/trunk; REF=$T/runs/EMPIAR-10028/baseline-30k-r1
           BASE="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0" ;;
      *) echo "bad specimen $sp"; exit 1 ;;
    esac
    envs="RELION_D4_LADDER=1"
    case $arm in
      PLF) TR=$TR_BASE; CKPT=3; export CONT_FLAGS="$BASE $AUTO" ;;
      PL)  TR=$TR_BASE; CKPT=3; export CONT_FLAGS="$BASE" ;;
      R5)  [[ $sp == bg ]] || exit 1; TR=$O/bg/PLF-v; CKPT=5; export CONT_FLAGS="$BASE $AUTO" ;;
      R7)  [[ $sp == bg ]] || exit 1; TR=$O/bg/PLF-v; CKPT=7; export CONT_FLAGS="$BASE $AUTO" ;;
      *) echo "bad arm $arm"; exit 1 ;;
    esac
    mkdir -p "$O/$sp"
    while true; do
      echo "[$(date -u +%FT%TZ)] start $sp/$name ckpt=it$(printf '%03d' $CKPT) from=$TR envs=[$envs] flags=[$CONT_FLAGS]"
      rc=0; bash "$S/d4p3_fork.sh" "$B" "$TR" "$CKPT" "$O/$sp/$name" "$REF" "$envs" > "$O/$sp/$name.fork.log" 2>&1 || rc=$?
      if [[ $rc == 0 ]]; then echo "[$(date -u +%FT%TZ)] done $sp/$name"; break
      elif [[ $rc == 3 ]]; then echo "[$(date -u +%FT%TZ)] AC_OFFLINE on $sp/$name, waiting" | tee -a $O/ac_retries.log
        while [[ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" != 1 ]]; do sleep 15; done; sleep 5
      else echo "[$(date -u +%FT%TZ)] ARM $sp/$name FAILED rc=$rc"; exit 1; fi
    done ) || exit 1
done
echo "[$(date -u +%FT%TZ)] CHAIN_DONE"
