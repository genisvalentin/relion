#!/usr/bin/env python3
"""List particles whose pose differs between two multi-body replays (row order = particle order, as posecmp.py).
usage: posediff.py REF_DIR OTHER_DIR [--star run_it001_data.star]"""
import sys
sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I64')
from posecmp import blocks, wrap
from pathlib import Path
args = sys.argv[1:]
star = 'run_it001_data.star'
if '--star' in args:
    i = args.index('--star'); star = args[i + 1]; del args[i:i + 2]
A, B = blocks(Path(args[0]) / star), blocks(Path(args[1]) / star)
n = 0
for name in sorted(k for k in A if k.startswith('data_images_body')):
    ca, ra = A[name]; cb, rb = B[name]
    ia = {c: ca.index(c) for c in ca}; ib = {c: cb.index(c) for c in cb}
    for row, (x, y) in enumerate(zip(ra, rb)):
        d = [round(abs(wrap(float(x[ia[c]]) - float(y[ib[c]]))), 3) for c in ('_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi')]
        o = [round(abs(float(x[ia[c]]) - float(y[ib[c]])), 3) for c in ('_rlnOriginXAngst', '_rlnOriginYAngst') if c in ia]
        if max(d) > 0.01 or (o and max(o) > 0.01):
            n += 1
            print(name, 'row', row, 'dang', d, 'doff', o)
print('changed', n)
