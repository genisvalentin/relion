#!/bin/bash
# D4 pass ladder BG verification forks (builds/D4L 274fc274), --continue from the BG trunk it003, scored like other D4 arms.
#   bg:PL-v  : RELION_D4_LADDER=1 + RELION_D4_LADDER_DUMP (debug dump; wall not used)
#   bg:PLF-v : RELION_D4_LADDER=1 + --auto_resol_angles --auto_ignore_angles (no dump)
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M2/tests; B=builds/D4L; O=$T/runs/D4/ladder
export SCORE_LOCK=1
TR=$T/runs/D4/pass3b/bg2/trunk; REF=$T/runs/INT3/verify-default-1/default/run
BASE="--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0"
for job in "$@"; do
  name=${job#*:}; D=$O/bg/$name; mkdir -p $O/bg
  case $name in
    PL-v)  mkdir -p $O/bg/dump_PL; ENVS="RELION_D4_LADDER=1,RELION_D4_LADDER_DUMP=$O/bg/dump_PL"; FL="$BASE" ;;
    PLF-v) ENVS="RELION_D4_LADDER=1"; FL="$BASE --auto_resol_angles --auto_ignore_angles" ;;
    *) echo "unknown $name"; exit 2 ;;
  esac
  echo "[$(date -u +%FT%TZ)] start bg/$name envs=[$ENVS] flags=[$FL]"
  CONT_FLAGS="$FL" bash $S/d4p3_fork.sh $B $TR 3 $D $REF "$ENVS" > $O/bg/$name.fork.log 2>&1; rc=$?
  echo "[$(date -u +%FT%TZ)] done bg/$name rc=$rc"
done
