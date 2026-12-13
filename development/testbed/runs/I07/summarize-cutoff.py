#!/usr/bin/env python3
"""Find observed fine reducer cutoffs where a small score error can reorder weights."""
import argparse
import json
import math
from pathlib import Path


import numpy as np

STARTS = (80, 160, 320, 400, 480, 560, 800, 920)
NEAR_LOG_GAP = .02  # Twice the unchanged 0.01 absolute score limit.


def read_block(path, first):
    files = sorted(path.glob('r*_it*_h*_p*.json'))
    ids = [int(f.stem.rsplit('_p', 1)[1]) for f in files]
    if sorted(ids) != list(range(first, first + 8)):
        raise ValueError(f'{path}: unexpected call IDs {ids}')
    rows = []
    for file in files:
        meta = json.loads(file.read_text())
        w = np.fromfile(file.with_suffix('.weight.f32'), '<f4').astype(float)
        cutoff = meta['cutoff']
        if w.size != meta['count'] or not np.isfinite(w).all() or np.any(w < 0) or not 0 < cutoff <= w.max():
            raise ValueError(f'{file}: incomplete or invalid weights or cutoff')
        removed, included = w[(w > 0) & (w < cutoff)], w[w >= cutoff]
        gap = math.log(included.min() / removed.max()) if removed.size else None
        sorted_nonzero = np.sort(w[w > 0])
        top = math.log(sorted_nonzero[-1] / sorted_nonzero[-2]) if sorted_nonzero.size >= 2 else None
        rows.append(dict(call=file.stem, start=first, candidates=w.size, cutoff_log_gap=gap, best_two_log_gap=top))
    return rows


def main(root, fixtures):
    return {fixture: summarize([r for first in STARTS for r in read_block(root / fixture / str(first) / 'fine', first)])
            for fixture in fixtures}


def summarize(rows):
    finite = sorted((r for r in rows if r['cutoff_log_gap'] is not None), key=lambda r: r['cutoff_log_gap'])
    competing = sorted((r for r in rows if r['best_two_log_gap'] is not None), key=lambda r: r['best_two_log_gap'])
    near = [r for r in finite if r['cutoff_log_gap'] <= NEAR_LOG_GAP]
    return dict(calls=len(rows), positive_rejected=len(finite), near_cutoff_log_gap=NEAR_LOG_GAP,
                near_cutoff=near, closest_cutoff=finite[:4], closest_argmax=competing[:4])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=Path)
    parser.add_argument('fixture', nargs='*', choices=('G3', 'L4', 'L5'))
    parser.add_argument('--block', type=int, metavar='FIRST', help='summarize one block from the given fine capture directory')
    args = parser.parse_args()
    if args.block is not None and (args.fixture or args.block < 0):
        parser.error('--block needs a nonnegative first ID and no fixture selector')
    result = (summarize(read_block(args.root, args.block)) if args.block is not None
              else main(args.root, args.fixture or ('G3', 'L5')))
    print(json.dumps(result, indent=2))
