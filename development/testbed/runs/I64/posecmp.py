#!/usr/bin/env python3
"""Per-body pose differences between replay runs of the same point (multi-body run_itNNN_data.star).

usage: posecmp.py REF_DIR OTHER_DIR [OTHER_DIR ...] [--star run_it001_data.star]
For each data_images_body_K block: particles whose rot/tilt/psi differ by more than 0.01 deg or whose origin differs by
more than 0.01 A, and the largest angular difference (raw Euler differences, wrapped to [-180, 180)).
"""
import sys
from pathlib import Path


def blocks(path):
    out, name, cols, rows, in_loop = {}, None, [], [], False
    for line in Path(path).read_text().splitlines():
        t = line.strip()
        if t.startswith('data_'):
            if name is not None:
                out[name] = (cols, rows)
            name, cols, rows, in_loop = t, [], [], False
        elif t == 'loop_':
            in_loop = True
        elif t.startswith('_') and in_loop:
            cols.append(t.split()[0])
        elif t and not t.startswith('#') and in_loop and cols:
            rows.append(t.split())
    if name is not None:
        out[name] = (cols, rows)
    return out


def wrap(d):
    return (d + 180.) % 360. - 180.


def main():
    args = sys.argv[1:]
    star = 'run_it001_data.star'
    if '--star' in args:
        i = args.index('--star'); star = args[i + 1]; del args[i:i + 2]
    ref, others = Path(args[0]), [Path(a) for a in args[1:]]
    A = blocks(ref / star)
    for o in others:
        B = blocks(o / star)
        for name in sorted(k for k in A if k.startswith('data_images_body')):
            ca, ra = A[name]; cb, rb = B[name]
            ia = {c: ca.index(c) for c in ca}; ib = {c: cb.index(c) for c in cb}
            assert len(ra) == len(rb)
            moved = 0; worst = 0.
            for x, y in zip(ra, rb):
                if '_rlnImageName' in ia and '_rlnImageName' in ib:
                    assert x[ia['_rlnImageName']] == y[ib['_rlnImageName']]
                dang = max(abs(wrap(float(x[ia[c]]) - float(y[ib[c]]))) for c in ('_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi'))
                doff = max(abs(float(x[ia[c]]) - float(y[ib[c]])) for c in ('_rlnOriginXAngst', '_rlnOriginYAngst') if c in ia)
                worst = max(worst, dang)
                if dang > 0.01 or doff > 0.01:
                    moved += 1
            print(f'{o.name:12s} {name:22s} particles with a changed pose: {moved:5d} of {len(ra)}  max angle diff {worst:.3f} deg')


if __name__ == '__main__':
    main()
