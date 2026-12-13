#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=${1:?fresh output directory}
[[ ! -e $D ]]
mkdir -p "$D"
for b in H14c C1-turing-fatbin; do
  (cd "$T/builds/$b" && sha256sum -c executables.sha256 && cat source.sha) > "$D/$b.receipt.txt"
done
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export OPENBLAS_NUM_THREADS=1 NTHREADS=4
unset EXTRA_FLAGS LAUNCH GPU_LOCK_ALLOW_BUSY
for v in ${!RELION_@}; do unset "$v"; done
for r in G3 L5; do
  for a in base cand; do
    b=H14c; [[ $a == base ]] || b=C1-turing-fatbin
    dir=$D/$r/$a; mkdir -p "$dir"
    # L5 deliberately reaches the existing BB7 aggregate kernel on Ada rather than BP8.
    opts=(); [[ $r != L5 ]] || opts=(RELION_BP8=0 RELION_BB7_BPAGG=1)
    flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" env "${opts[@]}" RELION_BIN="$T/builds/$b/bin" OUTDIR="$dir/run" bash "$T/fixtures/regimes/$r.sh" > "$dir/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$dir/run.log"
    if [[ $r == G3 ]]; then grep -E '^A0_TF32 gemms=[1-9][0-9]* ' "$dir/run.log"; fi
  done
  dir=$D/$r
  base=$dir/base/run/run_it001
  cand=$dir/cand/run/run_it001
  python3 "$T/runs/H7/s6/pose_ident.py" "${base}_data.star" "${cand}_data.star" | tee "$dir/poses.txt"
  grep -qx 'POSE_IDENTICAL=1' "$dir/poses.txt"
  python3 "$T/tools/compare_runs.py" "${base}_data.star" "${cand}_data.star" --mapA "${base}_class001.mrc" --mapB "${cand}_class001.mrc" --json "$dir/compare.json" | tee "$dir/compare.txt"
done
python3 - "$D" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); (p/'deleted_files.txt').write_text(''.join(f'{f}\n' for f in sorted(p.rglob('run_it*.mrc'))))
PY
bash "$T/tools/clean_run.sh" "$D"
echo C1_ADA_PARITY_RUNS_COMPLETE
