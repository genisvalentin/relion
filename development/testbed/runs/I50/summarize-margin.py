#!/usr/bin/env python3
"""Summarize the fixed calibration and held-out I50 same-call margin samples."""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent


def main():
    rows = []
    for group, firsts in (('same-call-qual', (112, 640)), ('same-call-holdout', (224, 864))):
        file = HERE / group / 'replay-verified.txt'
        text, marker = file.read_text().rstrip().rsplit('\n', 1)
        if marker != 'I50_SAME_CALL_MARGIN_REPLAY_PASS':
            raise ValueError(f'{file}: incomplete replay')
        data = json.loads(text)
        if len(data) != 32:
            raise ValueError(f'{file}: expected 32 calls')
        for regime in ('G3', 'RE2'):
            records = [r for r in data if r['regime'] == regime]
            ids = sorted(int(r['call'].rsplit('_p', 1)[1]) for r in records)
            if ids != [p for start in firsts for p in range(start, start+8)]:
                raise ValueError(f'{file}: wrong particles in {regime}: {ids}')
            gaps = {k: [r[k] for r in records if r[k] is not None] for k in ('cutoff_gap', 'top_two_gap')}
            n = sum(r['n'] for r in records)
            arms = {}
            for k in ('raw', 'production', 'W0', 'W4', 'W8', 'W16', 'W30'):
                trial = [r['arms'][k] for r in records]
                arms[k] = dict(pass_calls=sum(x['pass_gate'] for x in trial),
                               min_jaccard=min(x['jaccard'] for x in trial),
                               max_dropped_mass=max(x['dropped_mass'] for x in trial),
                               max_extra_parents=max(x['extra_parents'] for x in trial),
                               argmax_matches=sum(x['argmax_match'] for x in trial),
                               rescore_share=sum(x['rescored'] for x in trial)/n,
                               full_rescore_calls=sum(x['rescored'] == r['n'] for x,r in zip(trial, records)),
                               failed_calls=[r['call'] for x,r in zip(trial, records) if not x['pass_gate'] or not x['argmax_match']])
            rows.append(dict(group=group, regime=regime, calls=len(records), candidates=n,
                             min_cutoff_gap=min(gaps['cutoff_gap']), min_top_two_gap=min(gaps['top_two_gap']),
                             cutoff_near=sum(x <= .02 for x in gaps['cutoff_gap']),
                             top_two_near=sum(x <= .02 for x in gaps['top_two_gap']),
                             max_raw_error=max(r['max_raw_error'] for r in records),
                             bound_exceeded=sum(r['bound_exceeded'] for r in records),
                             max_reducer_l1=max(r['reducer_l1'] for r in records), arms=arms))
    print(json.dumps(rows, indent=2))


if __name__ == '__main__':
    main()
