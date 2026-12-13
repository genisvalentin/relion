#!/usr/bin/env python3
"""Verify fine-score replay with regenerated phases on the three retained BG blocks.

Run under the shared build/bench lock; read existing captures without editing them.
"""
import json
from pathlib import Path
import subprocess
import sys

from replay_translations import sample_args

CASES = ((250, 'fine-diff2-v1'), (700, 'fine-diff2-ada-700'), (480, 'fine-diff2-ada-480'))
MARKER = '\nI07_FINE_DIFF2_REPLAY_PASS'
HERE = Path(__file__).resolve().parent



def main(out):
    out.mkdir(exist_ok=False)
    summary = []
    for first, name in CASES:
        for fixture in ('G3', 'L5'):
            folder = HERE / name / fixture
            cmd = [sys.executable, str(HERE / 'replay_diff2.py'), str(folder / 'fine'), str(folder / 'coarse'),
                   '--first', str(first), '--interpolation', 'ada', *sample_args(folder)]
            p = subprocess.run(cmd, capture_output=True, text=True)
            (out / f'{fixture}-{first}.txt').write_text(p.stdout)
            (out / f'{fixture}-{first}.err').write_text(p.stderr)
            rows = json.loads(p.stdout.split(MARKER, 1)[0]) if p.stdout else []
            summary.append(dict(fixture=fixture, first=first, calls=len(rows), exit_code=p.returncode,
                                phases=cmd[-8:], max_phase_err=max((r['phase_error'] for r in rows), default=None),
                                max_score_err=max((r['score_err'] for r in rows), default=None),
                                max_pmax_err=max((abs(r['pmax']-r['pred_pmax']) for r in rows), default=None),
                                min_jaccard=min((r['jaccard'] for r in rows), default=None),
                                all_argmax=all(r['argmax'] for r in rows)))
    report = json.dumps(summary, indent=2)
    (out / 'summary.json').write_text(report + '\n')
    print(report)
    if any(row['exit_code'] or row['calls'] != 8 for row in summary):
        raise SystemExit(1)
    print('I07_TRANSLATION_REPLAY_PASS')


if __name__ == '__main__':
    main(Path(sys.argv[1]))
