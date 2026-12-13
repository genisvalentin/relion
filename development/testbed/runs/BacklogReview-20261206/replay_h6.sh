#!/usr/bin/env bash
# H6: matched single order-6 TRPV5-50K checkpoint replays; no new schedule or full-refinement claim.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=$T/runs/BacklogReview-20261206
TR=$T/runs/EMPIAR-10256/baseline-50k-r1
DATA=$T/datasets/EMPIAR-10256
R=$T/runs/TRPV5P/replay.sh
CPU_LOCK=/tmp/relion-opt-build-or-bench.lock
P=$TR/run/run_it017
check_power() {
  [[ $(< /sys/class/power_supply/AC/online) == 1 && $(< /sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
}
check_power || { echo 'H6: requires AC and performance EPP'; exit 3; }
for f in optimiser.star data.star sampling.star half1_model.star half2_model.star half1_class001.mrc half2_class001.mrc; do [[ -s ${P}_$f ]]; done
for f in reference.mrc mask.mrc subset50k.mrcs subset50k.star; do [[ -s $DATA/$f ]]; done
[[ ! -e $D/H6 ]]; mkdir "$D/H6"
{
  sha256sum "$0" "$R" "${P}"_*
  for b in A9 H14b; do (cd "$T/builds/$b"; printf '%s ' "$b"; cat source.sha; sha256sum -c executables.sha256; cat executables.sha256); done
  nvidia-smi --query-gpu=name,driver_version --format=csv
} > "$D/H6/receipt.txt"
replay() {
  local name=$1 b=$2
  local o=$D/H6/$name
  check_power || { echo 'power state changed before arm'; return 3; }
  echo "$(date -u +%FT%TZ) $name $b"
  CKPT=17 FINAL=0 KEEP=1 PAD=1 TRUNK="$TR" bash "$R" "$o" "$b" plain
  LC_ALL=C grep -ax 'EXIT_CODE 0' "$o/run.log"
  for f in data.star sampling.star half1_class001.mrc half2_class001.mrc; do [[ -s $o/run_it018_$f ]]; done
  check_power || { echo 'power state changed during arm'; return 3; }
  flock -w 120 "$CPU_LOCK" bash -c '[ -s "$1/run_it018_data.star" ] || exit 4; find "$1" -maxdepth 1 -name "run_it*.mrc" -print > "$1/deleted_files.txt"; bash "$2/tools/clean_run.sh" "$1"' _ "$o" "$T"
}
replay warmup A9
replay base1 A9
replay cand1 H14b
replay cand2 H14b
replay base2 A9
echo 'H6_REPLAY_DONE'
