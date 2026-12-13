#!/usr/bin/env bash
# Re-score retained runs; never overwrite the postprocessed STAR or rerun refinement.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
V=/workspace/projects/RELION-opt/RELION-CUDA-Development
Q=$T/runs/Release11/qualification
exec 9>/tmp/relion-opt-build-or-bench.lock
flock 9
export OPENBLAS_NUM_THREADS=1
for arm in base1 cand1 base2 cand2 base3 cand3; do
  d=$Q/$arm
  grep -qx 'EXIT_CODE 0' "$d/run.log"
  grep -Fq -- '--mask MaskCreate/job020/mask.mrc' "$d/run/pp/postprocess.star"
  grep -Fq -- '--angpix 1.244 --auto_bfac --autob_lowres 10' "$d/run/pp/postprocess.star"
  python3 "$T/tools/refine_report.py" table "$d" --md "$d/iterations.md" --json "$d/iterations.json" > /dev/null
  # The vault parser expects run.log and pp/ in the same directory.
  if [[ ! -e $d/run/run.log ]]; then ln -s ../run.log "$d/run/run.log"; fi
done
{
  for n in 1 2 3; do
    python3 "$T/tools/fsc_metrics.py" --gate "$Q/base$n/run" "$Q/cand$n/run"
  done
  python3 "$T/tools/fsc_metrics.py" --gate "$T/runs/L3/baseline_pad1" "$Q/cand1/run" "$Q/cand2/run" "$Q/cand3/run"
} | tee "$Q/fsc-gates.txt"
[[ $(grep -c 'strict=PASS' "$Q/fsc-gates.txt") == 6 ]]
cd "$V/tools"
python3 - "$Q" "$T/runs/L3/baseline_pad1" <<'PY'
import json, sys
from pathlib import Path
from relopt import report, schema
q = Path(sys.argv[1])
pairs = [(q/f'base{n}/run', q/f'cand{n}/run', first)
         for n, first in enumerate(('v10', 'v11-default', 'v10'), 1)]
# Standard Release does not capture the per-iteration E-step timers.
c = report.build_comparison(pairs, fixture='FIX-BG-L3', control='v10',
    candidate='v11-default', pinned=sys.argv[2], iteration_matched=False)
schema.check(c, 'paired-comparison')
assert c['quality']['all_pass_strict']
(q/'comparison.json').write_text(json.dumps(c, indent=2) + '\n')
(q/'comparison.md').write_text(report.md_comparison(c) + '\n')
print(report.md_comparison(c))
PY
python3 "$T/tools/refine_report.py" fsc "v10=$Q/base1@final" "v11=$Q/cand1@final" \
  --svg "$Q/fsc.svg" --md "$Q/fsc-pair1.md" --diff
bash "$T/tools/clean_run.sh" "$Q"/{warm,base1,cand1,base2,cand2,base3,cand3} > "$Q/cleanup.txt"
echo V11_RETAINED_SCORE_PASS
