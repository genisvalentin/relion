#!/usr/bin/env python3
"""Relative RMS difference of the per-body maps of replay runs against a reference run of the same point.

usage: mapcmp.py REF_DIR OTHER_DIR [OTHER_DIR ...] [--json OUT]
Compares every run_it*_half*_body*.mrc present in REF_DIR (header skipped, float32 data) with the same file name in
each OTHER_DIR: rel_rms = ||a - b|| / ||a||, max_abs = max |a - b|. The first OTHER_DIR should be a same-arm repeat
(atomic-order floor); later ones are judged against it.
"""
import json, sys
from pathlib import Path
import numpy as np

sys.path.insert(0, '/opt/relion-opt-tools/testbed/tools')
from mrc_np import read_mrc  # noqa: E402


def main():
    args = sys.argv[1:]
    out = None
    if '--json' in args:
        i = args.index('--json'); out = Path(args[i + 1]); del args[i:i + 2]
    ref, others = Path(args[0]), [Path(a) for a in args[1:]]
    names = sorted(p.name for p in ref.glob('run_it*_half*_body*.mrc'))
    assert names, f'no per-body half maps in {ref}'
    res = {}
    print('| map | ' + ' | '.join(f'{o.name} rel_rms / max_abs' for o in others) + ' |')
    print('|---|' + '---|' * len(others))
    for n in names:
        a = read_mrc(str(ref / n))[0].astype(np.float64)
        row = {}
        for o in others:
            b = read_mrc(str(o / n))[0].astype(np.float64)
            d = a - b
            row[o.name] = dict(rel_rms=float(np.sqrt((d * d).sum() / (a * a).sum())), max_abs=float(np.abs(d).max()))
        res[n] = row
        print(f'| {n} | ' + ' | '.join(f"{row[o.name]['rel_rms']:.3e} / {row[o.name]['max_abs']:.3e}" for o in others) + ' |')
    if out:
        out.write_text(json.dumps(dict(ref=str(ref), others=[str(o) for o in others], maps=res), indent=2) + '\n')


if __name__ == '__main__':
    main()
