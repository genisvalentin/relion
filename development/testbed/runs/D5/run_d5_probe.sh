#!/bin/bash
# D5 fixed-control campaign (builds/D5, wp/D5-frac): --continue forks from native trunks' it003, native flags.
#   N = native (same build); CSxx = RELION_D5_FRAC_SEARCH=0.xx (coarse->fine parents, global only);
#   FMxx = RELION_D5_FRAC_M=0.xx (fine M-step significance, global only); Jxx = both.
# Based on runs/D4/fp3/run_fp3.sh (locks, AC guard, scoring via d4p3_fork.sh).
# D4 arm FP3 campaign:
#   FP3: --continue fork from the native trunk's it003 with builds/D4M2 (50401370),
#        CONT_FLAGS = base + --auto_resol_angles --auto_ignore_angles,
#        envs RELION_D4_PASS3=1,RELION_D4_PASS3_FROM=4 (pass 3 global+local, UNGATED)
# Locks: d4p3_fork.sh (wp/D4-mover2) takes /tmp/relion-opt-build-or-bench.lock + gpu_lock.sh
# (GPU_LOCK_ALLOW_BUSY unset), and SCORE_LOCK=1 holds the bench lock during scoring/postprocessing.
# Timing is invalid on battery: exit 3 = AC offline -> wait for AC and retry.
# Usage: run_fp3.sh sp:ARM[-N] ...   e.g. run_fp3.sh bg:FP3 bg:FP3-2 ha:FP3 rib:FP3
# Fork source: the campaign trunks by default. FP3_TRUNKS=<root> overrides the trunk root
# (fork checkpoint = $FP3_TRUNKS/<sp>, a native trunk of the same fixture) — used only when a
# trunk's it003 maps are unavailable.
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M2/tests; B=builds/D5; O=$T/runs/D5/probe
export SCORE_LOCK=1
AUTO="--auto_resol_angles --auto_ignore_angles"
# preflight: the fork build must match its recorded executable hashes
(cd "$T/$B" && sha256sum -c executables.sha256) > "$O/exe_preflight_$(date -u +%Y%m%dT%H%M%SZ).txt" 2>&1 \
  || { echo "builds/D5 executable hash mismatch — refusing to run"; exit 4; }

for job in "$@"; do
  sp=${job%%:*}; name=${job#*:}; arm=${name%%-*}
  ( unset FIXTURE POSTPROC ANGPIX MASK PROJ CONT_FLAGS
    case $sp in
      bg)  if [[ -n ${FP3_TRUNKS:-} ]]; then TR=$FP3_TRUNKS/bg; else TR=$T/runs/D4/fp3/trunk/bg; fi
           REF=$T/runs/INT3/verify-default-1/default/run
           BASE_FLAGS="--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0" ;;
      ha)  export POSTPROC=postproc_ha50k.sh ANGPIX=1.31 MASK=$T/datasets/EMPIAR-10097/50k/mask.mrc PROJ=$T/datasets/EMPIAR-10097/50k
           if [[ -n ${FP3_TRUNKS:-} ]]; then TR=$FP3_TRUNKS/ha; else TR=$T/runs/D4/global/trunk/ha; fi
           REF=$T/runs/EMPIAR-10097/baseline-50k-r1
           BASE_FLAGS="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0" ;;
      rib) export POSTPROC=postproc_rib30k.sh ANGPIX=1.34 MASK=$T/datasets/EMPIAR-10028/30k/mask.mrc PROJ=$T/datasets/EMPIAR-10028/30k
           if [[ -n ${FP3_TRUNKS:-} ]]; then TR=$FP3_TRUNKS/rib; else TR=$T/runs/D4/global/trunk/rib; fi
           REF=$T/runs/EMPIAR-10028/baseline-30k-r1
           BASE_FLAGS="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0" ;;
      *) echo "bad specimen $sp"; exit 1 ;;
    esac
    CKPT=3; export CONT_FLAGS="$BASE_FLAGS"
    case $arm in
      N)    envs="" ;;                                                   # native, same build
      CS99) envs="RELION_D5_FRAC_SEARCH=0.99" ;;
      CS95) envs="RELION_D5_FRAC_SEARCH=0.95" ;;
      FM99) envs="RELION_D5_FRAC_M=0.99" ;;
      FM95) envs="RELION_D5_FRAC_M=0.95" ;;
      J99)  envs="RELION_D5_FRAC_SEARCH=0.99,RELION_D5_FRAC_M=0.99" ;;
      J95)  envs="RELION_D5_FRAC_SEARCH=0.95,RELION_D5_FRAC_M=0.95" ;;
      *) echo "bad arm $arm"; exit 1 ;;
    esac
    if [[ $arm == N ]]; then envs="RELION_STAGE_TIMERS=1"; else envs="${envs:+$envs,}RELION_STAGE_TIMERS=1"; fi
    mkdir -p "$O/$sp"
    unset ALLOW_BATTERY
    while true; do
      echo "[$(date -u +%FT%TZ)] start $sp/$name ckpt=it$(printf '%03d' "$CKPT") from=$TR envs=[$envs] flags=[$CONT_FLAGS]"
      rc=0
      bash "$S/d4p3_fork.sh" "$B" "$TR" "$CKPT" "$O/$sp/$name" "$REF" "$envs" > "$O/$sp/$name.out" 2>&1 || rc=$?
      if [[ $rc == 0 ]]; then
        echo "[$(date -u +%FT%TZ)] done $sp/$name (ckpt=it$(printf '%03d' "$CKPT"))"
        break
      elif [[ $rc == 3 ]]; then
        msg="[$(date -u +%FT%TZ)] AC_OFFLINE (exit 3) on $sp/$name — waiting for AC online before retrying"
        echo "$msg" | tee -a "$O/ac_retries.log"
        while [[ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" != 1 ]]; do sleep 15; done
        sleep 5
      else
        echo "[$(date -u +%FT%TZ)] ARM $sp/$name FAILED (rc=$rc)"
        exit 1
      fi
    done
  ) || exit 1
done
echo "[$(date -u +%FT%TZ)] CHAIN_DONE"
