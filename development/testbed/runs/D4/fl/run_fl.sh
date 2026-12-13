#!/bin/bash
# D4 arm FL campaign:
#   N2 : native --continue fork from trunk it003 with builds/D4M2 (50401370), no RELION_D4_* env, no extra flags
#   FL : --continue fork from N2's last global update it<g> (last update with healpix order < 4)
#        with --auto_resol_angles --auto_ignore_angles added to CONT_FLAGS, builds/D4M2, no RELION_D4_* env
# Locks: d4p3_fork.sh (wp/D4-mover2) takes /tmp/relion-opt-build-or-bench.lock + gpu_lock.sh (GPU_LOCK_ALLOW_BUSY unset),
# and SCORE_LOCK=1 holds the bench lock during scoring/postprocessing.
# Usage: run_fl.sh sp:ARM[-N] ...   e.g. run_fl.sh bg:N2 bg:FL bg:FL-2
set -u
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4M2/tests; B=builds/D4M2; O=$T/runs/D4/fl
export SCORE_LOCK=1
AUTO="--auto_resol_angles --auto_ignore_angles"

last_global_it() {
  python3 - "$1" <<'PY'
import glob, os, re, sys
run = os.path.join(sys.argv[1], 'run')
orders = {}
for p in glob.glob(os.path.join(run, 'run_it*_sampling.star')):
    m = re.search(r'run_it(\d+)_sampling\.star$', p)
    if not m:
        continue
    it = int(m.group(1))
    if it < 1:
        continue
    for line in open(p):
        if line.startswith('_rlnHealpixOrder'):
            orders[it] = int(line.split()[1])
            break
its = sorted(orders)
if not its:
    raise SystemExit("no sampling.star files found")
local_its = [i for i in its if orders[i] >= 4]
if not local_its:
    raise SystemExit(f"no local (order>=4) update found in {orders}")
k = local_its[0]
g = k - 1
assert g in orders and orders[g] < 4, f"unexpected schedule around switch g={g}, k={k}: {orders}"
for suf in ('optimiser.star', 'sampling.star', 'data.star',
            'half1_model.star', 'half2_model.star',
            'half1_class001.mrc', 'half2_class001.mrc'):
    req = os.path.join(run, f'run_it{g:03d}_{suf}')
    if not os.path.exists(req):
        raise SystemExit(f"missing required checkpoint file: {req}")
print(g)
PY
}

for job in "$@"; do
  sp=${job%%:*}; name=${job#*:}; arm=${name%%-*}
  ( unset FIXTURE POSTPROC ANGPIX MASK PROJ CONT_FLAGS
    case $sp in
      bg)  TR_BASE=$T/runs/D4/pass3b/bg2/trunk; REF=$T/runs/INT3/verify-default-1/default/run
           BASE_FLAGS="--dont_combine_weights_via_disc --preread_images --pool 30 --j 4 --gpu 0" ;;
      ha)  export FIXTURE=HA50K.sh POSTPROC=postproc_ha50k.sh ANGPIX=1.31 MASK=$T/datasets/EMPIAR-10097/50k/mask.mrc PROJ=$T/datasets/EMPIAR-10097/50k
           TR_BASE=$T/runs/D4/pass3c/ha/trunk; REF=$T/runs/EMPIAR-10097/baseline-50k-r1
           BASE_FLAGS="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0" ;;
      rib) export FIXTURE=RIB30K.sh POSTPROC=postproc_rib30k.sh ANGPIX=1.34 MASK=$T/datasets/EMPIAR-10028/30k/mask.mrc PROJ=$T/datasets/EMPIAR-10028/30k
           TR_BASE=$T/runs/D4/pass3c/rib/trunk; REF=$T/runs/EMPIAR-10028/baseline-30k-r1
           BASE_FLAGS="--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0" ;;
      *) echo "bad specimen $sp"; exit 1 ;;
    esac
    envs=""
    case $arm in
      N2) TR=$TR_BASE; CKPT=3; export CONT_FLAGS="$BASE_FLAGS" ;;
      FL) TR=$O/$sp/N2
          CKPT=$(last_global_it "$TR") || { echo "cannot determine last global update g from $TR"; exit 1; }
          export CONT_FLAGS="$BASE_FLAGS $AUTO" ;;
      *) echo "bad arm $arm"; exit 1 ;;
    esac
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
