#!/usr/bin/env bash
# Post-run companion for the I56 experiment; does not touch GPU or maps.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
O=${1:?campaign directory}
grep -qx 'JSCALE_DONE' "$O/ab.log"
for a in base8a cand8a cand8b base8b base8c cand8c cand12 cand16; do
  D=$O/paired/$a
  grep -qx 'EXIT_CODE 0' "$D/run.log"
  test -s "$D/run/pp/postprocess.star"
  python3 "$T/tools/refine_report.py" table "$D" --md "$D/iterations.md" --json "$D/iterations.json"
done
python3 "$T/tools/refine_report.py" fsc "off=$O/paired/base8a@final" "on=$O/paired/cand8a@final" --svg "$O/fsc.svg" --diff --md "$O/fsc.md"
python3 - "$O" <<'PY'
from pathlib import Path
from statistics import median
import re, sys
p = Path(sys.argv[1]); text = (p / 'ab.log').read_text()
w = {arm: float(s) for arm, s in re.findall(r'^(\S+) WALL_SECONDS (\S+) EXIT_CODE 0', text, re.M)}
gate_lines = re.findall(r'0\.10 A=(\w+); strict=(\w+)', text)
assert len(gate_lines) == 12, gate_lines
assert all(verdict == ('PASS','PASS') for verdict in gate_lines), gate_lines
for x in 'abc':
    print(x, 'control', w[f'base8{x}'], 'candidate', w[f'cand8{x}'])
d = [w[f'cand8{x}']/w[f'base8{x}']-1 for x in 'abc']
print(f'paired median {100*median(d):+.2f}% (range {100*min(d):+.2f}% to {100*max(d):+.2f}%)')
print('candidate j12/j16',w['cand12'],w['cand16'])
for arm, wall in w.items():
    print(f'{arm}: {601.0/wall:.2f}x vs pinned v1')
print('ALL_GATES_PASS')
PY
