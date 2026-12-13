#!/usr/bin/env python3
"""FIX-BG-L3 output comparison (single body): l3cmp.py REF_DIR OTHER_DIR [OTHER_DIR ...]
Maps: rel_rms = ||a - b|| / ||a|| and max_abs for the final half maps and the final map.
Poses: particles of run_data.star whose rot/tilt/psi differ by > 0.01 deg or origin by > 0.01 A; largest angle diff.
The first OTHER_DIR should be a same-arm repeat (atomic-order floor); later ones are judged against it."""
import sys
from pathlib import Path
import numpy as np

sys.path.insert(0, '/opt/relion-opt-tools/testbed/tools')
from mrc_np import read_mrc  # noqa: E402

MAPS = ['run_half1_class001_unfil.mrc', 'run_half2_class001_unfil.mrc', 'run_class001.mrc']


def poses(path):
    cols, rows, blk = [], {}, None
    for line in open(path):
        t = line.strip()
        if t.startswith('data_'):
            blk, cols = t, []
            continue
        if blk != 'data_particles':
            continue
        if t.startswith('_rln'):
            cols.append(t.split()[0])
        elif t and not t.startswith(('loop_', '#')) and cols:
            f = t.split()
            if len(f) != len(cols):
                continue
            d = dict(zip(cols, f))
            rows[d['_rlnImageName']] = tuple(float(d[k]) for k in ('_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi', '_rlnOriginXAngst', '_rlnOriginYAngst'))
    return rows


def wrap(x):
    return (x + 180.) % 360. - 180.


ref = Path(sys.argv[1])
rp = poses(ref / 'run_data.star')
for o in map(Path, sys.argv[2:]):
    out = []
    for m in MAPS:
        a, b = read_mrc(ref / m)[0].astype(np.float64), read_mrc(o / m)[0].astype(np.float64)
        out.append(f'{m.split("_")[1]}:{np.linalg.norm(a - b) / np.linalg.norm(a):.2e}/{np.abs(a - b).max():.1e}')
    op = poses(o / 'run_data.star')
    nd, mx = 0, 0.
    for k, v in rp.items():
        w = op[k]
        da = max(abs(wrap(v[i] - w[i])) for i in range(3))
        do = max(abs(v[i] - w[i]) for i in (3, 4))
        nd += da > 0.01 or do > 0.01
        mx = max(mx, da)
    print(f'L3CMP {ref.name} vs {o.name}: maps rel_rms/max_abs {" ".join(out)}; poses {len(rp)} particles, {nd} differ, max angle diff {mx:.3f} deg')
