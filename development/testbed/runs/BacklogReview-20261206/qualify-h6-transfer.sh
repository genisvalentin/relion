#!/usr/bin/env bash
# Final-map transfer of the barrier-only H7 candidate. Not a paired performance claim.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=${1:?fresh output directory}
B=H14c
REF=$T/runs/EMPIAR-10256/int5-50k-r1/run
DS=$T/datasets/EMPIAR-10256
[[ ! -e $D ]]
[[ $(<"$T/builds/$B/source.sha") == 3b93b77b6fbde30b6d4094e4713757ed7853a2e7 ]]
[[ $(<"$REF/../source.sha") == 3aa22d60c0b1a18e7990354980a0ae44d2e647df ]]
[[ -s $REF/pp/postprocess.star ]]
grep -Fq -- "--mask $DS/mask.mrc" "$REF/pp/postprocess.star"
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(</sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference) == performance ]]
mkdir -p "$D"
cp "$T/fixtures/TRPV5-50K.sh" "$D/command.sh"
cp "$T/builds/$B/source.sha" "$D/source.sha"
(cd "$T/builds/$B" && sha256sum -c executables.sha256) > "$D/build-receipt.txt"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export OPENBLAS_NUM_THREADS=1 RELION_BIN="$T/builds/$B/bin" OUTDIR="$D/run" NTHREADS=4 NRANKS=3 PAD=1
unset GPU_LOCK_ALLOW_BUSY EXTRA_FLAGS RANK_WRAPPER
for v in ${!RELION_@}; do [[ $v == RELION_BIN ]] || unset "$v"; done
{
  exec 8<>/tmp/relion-opt-build-or-bench.lock
  flock -x 8
  (cd "$DS" && sha256sum -c reference.sha256 subset50k.sha256 subset50k-star.sha256) > "$D/input-receipt.txt"
  "$T/gpu_lock.sh" bash -c 'bash "$1/tools/runmon.sh" "$2/runmon.csv" "$$" "$3/subset50k.mrcs" & m=$!; trap "kill $m 2>/dev/null || true" EXIT; bash "$2/command.sh"' _ "$T" "$D" "$DS" > "$D/run.log" 2>&1
}
grep -qx 'EXIT_CODE 0' "$D/run.log"
for h in 1 2; do test -s "$D/run/run_half${h}_class001_unfil.mrc"; done
bash "$T/tools/postproc_trpv5.sh" "$D/run" > "$D/postprocess.txt"
python3 "$T/tools/fsc_metrics.py" --gate "$REF" "$D/run" | tee "$D/gate.txt"
python3 "$T/tools/refine_report.py" table "$D" --md "$D/iterations.md" --json "$D/iterations.json"
python3 "$T/tools/refine_report.py" fsc "v9=$REF@final" "candidate=$D@final" --svg "$D/fsc.svg" --diff --md "$D/fsc.md"
python3 - "$D" <<'PY'
from pathlib import Path
import sys
base = Path(sys.argv[1])
files = sorted(p for p in base.rglob('*') if p.is_file() and (p.name.startswith('run_it') and p.suffix == '.mrc' or p.suffix in ('.bild','.sqlite','.qdstrm') or 'pp' in p.parts and p.suffix == '.mrc'))
(base / 'deleted_files.txt').write_text(''.join(f'{p}\n' for p in files))
PY
bash "$T/tools/clean_run.sh" "$D"
grep -Fq '0.10 A=PASS' "$D/gate.txt"
grep -E '^(EXIT_CODE|WALL_SECONDS)' "$D/run.log"
printf 'TRANSFER_COMPLETE %s\n' "$D"
