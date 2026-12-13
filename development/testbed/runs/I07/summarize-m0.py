#!/usr/bin/env python3
"""Validate both held-out fixture grids and summarize retained M0 receipts."""
import argparse
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent


def receipt(path, marker):
    text, observed = path.read_text().rstrip().rsplit('\n', 1)
    if observed != marker:
        raise ValueError(f'{path}: missing {marker}')
    return json.loads(text)


def checks(rows, first, coarse):
    key = 'raw_error' if coarse else 'score_err'
    ids = sorted(int(r['call'].rsplit('_p', 1)[1]) for r in rows)
    if ids != list(range(first, first+8)):
        raise ValueError(f'missing or duplicated calls: {ids}')
    ep = max(r['pmax_error'] if coarse else abs(r['pmax']-r['pred_pmax']) for r in rows)
    sc = max(r[key] for r in rows)
    l1 = max(r['posterior_l1'] for r in rows)
    j = min(r['jaccard'] for r in rows)
    if not (sc <= .01 and ep <= .005 and l1 <= .01 and j >= .999 and all(r['argmax'] for r in rows)):
        raise ValueError(f'unchanged scoring gate failed for particles {ids}')
    return dict(first=first, calls=len(rows), candidates=sum(r['n'] for r in rows),
                max_score_error=sc, max_pmax_error=ep, max_posterior_l1=l1, min_jaccard=j)


def main():
    result = {}
    for fixture, scope in (('G3', 'global'), ('L5', 'local')):
        grid = json.loads((HERE/f'{scope}-coarse-grid-verified/summary.json').read_text())
        if grid['calls'] != 16 or grid['failed'] or grid['max_euler_error'] > 2e-6 or grid['max_phase_error'] > 1e-6:
            raise ValueError(f'{fixture}: coarse candidate-grid check failed')
        result[fixture] = {'coarse': [], 'fine': [], 'coarse_grid': grid}
        for first in (112, 640):
            d = HERE/'coarse-scoring-qual'/fixture/str(first)
            rows = receipt(d/'scoring.txt', 'I07_K1_COARSE_SCORING_PASS')
            reducer = receipt(d/'reducer.txt', 'I07_COARSE_REDUCER_PILOT_PASS')
            if {r['call'] for r in reducer} != {r['call'] for r in rows} or not all(r['weight_mask_exact'] for r in reducer):
                raise ValueError(f'{d}: unconfirmed reducer join')
            result[fixture]['coarse'].append(checks(rows, first, True))
        fine = json.loads((HERE/f'{scope}-orientation-seed-final/calls.json').read_text())
        if len(fine) != 24 or not all(r['pass_gate'] and r['euler_error'] == 0 for r in fine):
            raise ValueError(f'{fixture}: incomplete exact Euler verification')
        for first in (250, 480, 700):
            result[fixture]['fine'].append(checks([r for r in fine if r['first'] == first], first, False))
    print(json.dumps(result, indent=2))
    print('I07_M0_ADA_SCOPE_PASS')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.parse_args()
    main()
