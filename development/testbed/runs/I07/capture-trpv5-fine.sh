#!/usr/bin/env bash
# Replay one regular order-6 local iteration with bounded I07 same-call captures.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
T=/opt/relion-opt-tools/testbed
B=$T/builds/I07FineCapture
L=/tmp/relion-opt-build-or-bench.lock
TRUNK=$T/runs/EMPIAR-10256/baseline-50k-r1
CK=$TRUNK/run/run_it017
DS=$T/datasets/EMPIAR-10256
D=$(realpath -m "${1:?fresh result directory required}")
first=${2:-250}
[[ $first =~ ^[0-9]+$ && ! -e $D && $(< "$B/source.sha") == d654812dfb9a9f43f7960ba05618d850878d5e78 ]]
[[ $(< /sys/class/power_supply/AC/online) == 1 ]] || { printf 'AC offline; replay not started\n' >&2; exit 3; }
receipt=$(cd "$B" && cat source.sha && sha256sum -c executables.sha256)
for input in "$CK"_{optimiser,data,sampling,half1_model,half2_model}.star \
             "$CK"_half{1,2}_class001.mrc "$DS"/{mask.mrc,subset50k.mrcs}; do
  [[ -s $input && -r $input ]] || { printf 'Missing replay input: %s\n' "$input" >&2; exit 2; }
done
mkdir -p "$D"/{coarse,fine}
printf '%s\n' "$receipt" > "$D/build.txt"
sha256sum "$CK"_{optimiser,data,sampling,half1_model,half2_model}.star "$CK"_half{1,2}_class001.mrc > "$D/checkpoint.sha256"
export OPENBLAS_NUM_THREADS=1
unset MPI_EXTRA RELION_EXE CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
CKPT=17 FINAL=0 PAD=1 KEEP=1 TRUNK="$TRUNK" bash "$T/runs/TRPV5P/replay.sh" "$D/replay" I07FineCapture plain \
  "RELION_I07_CAPTURE_DIR=$D/coarse" "RELION_I07_FINE_CAPTURE_DIR=$D/fine" \
  RELION_I07_FINE_SCORING=1 "RELION_I07_FIRST_PARTICLE=$first"
grep -qx 'EXIT_CODE 0' "$D/replay/run.log"
status=0
flock "$L" python3 summarize-cutoff.py "$D/fine" --block "$first" > "$D/cutoff.json" || status=1
flock "$L" python3 replay_fine.py "$D/fine" "$D/coarse" --mode local > "$D/reducer.txt" 2> "$D/reducer.err" || status=1
flock "$L" python3 replay_diff2.py "$D/fine" "$D/coarse" --first "$first" --interpolation ada > "$D/scoring.txt" 2> "$D/scoring.err" || status=1
exit "$status"
