#!/usr/bin/env python3
"""I63: compare the per-body outputs of two one-update multi-body runs (instrumentation must not change results).

usage: compare_outputs.py DIR_A DIR_B ITER [--label NAME]

Per body: particles whose pose (rot, tilt, psi, origin x/y) differs by more than 1e-3 deg / 1e-3 A, the largest
differences, and the relative RMS difference of each written half map (run_itNNN_halfH_bodyBBB_unfil.mrc). Report the
same numbers for a same-binary repeat pair as the floor: GPU float order differs run to run, so identity is not expected.
"""
import json, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/tools')
from starfile_np import read_star
from mrc_np import read_mrc

a, b, it = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3])
label = sys.argv[sys.argv.index('--label') + 1] if '--label' in sys.argv else f'{a.name} vs {b.name}'
res = dict(label=label, a=str(a), b=str(b), iter=it, bodies={})
# the joined final pass writes run_data.star instead of run_itNNN_data.star (its pre-join half maps keep the it prefix)
star = lambda d: d / f'run_it{it:03d}_data.star' if (d / f'run_it{it:03d}_data.star').exists() else d / 'run_data.star'
sa, sb = read_star(str(star(a))), read_star(str(star(b)))
res['data_star'] = [str(star(a)), str(star(b))]
# body blocks carry no image names: their rows follow data_particles, which must list the same images in the same order
pa, pb = sa.block('data_particles').loops[0], sb.block('data_particles').loops[0]
assert list(pa['rlnImageName']) == list(pb['rlnImageName']) and list(pa['rlnRandomSubset']) == list(pb['rlnRandomSubset'])
for k in (1, 2, 3):
    la, lb = sa.block(f'data_images_body_{k}').loops[0], sb.block(f'data_images_body_{k}').loops[0]
    assert la.nrows == lb.nrows == pa.nrows
    d = {}
    worst = np.zeros(la.nrows, bool)
    for col, tol in (('rlnAngleRot', 1e-3), ('rlnAngleTilt', 1e-3), ('rlnAnglePsi', 1e-3),
                     ('rlnOriginXAngst', 1e-3), ('rlnOriginYAngst', 1e-3)):
        x = np.abs(np.asarray(la[col], float) - np.asarray(lb[col], float))
        if col != 'rlnAngleTilt' and col.startswith('rlnAngle'):
            x = np.minimum(x, 360 - x)
        worst |= x > tol
        d[col + '_max'] = float(x.max())
    d['particles_differing'] = int(worst.sum())
    d['particles'] = int(la.nrows)
    for h in (1, 2):
        fa, fb = a / f'run_it{it:03d}_half{h}_body{k:03d}_unfil.mrc', b / f'run_it{it:03d}_half{h}_body{k:03d}_unfil.mrc'
        if fa.exists() and fb.exists():
            va, vb = read_mrc(str(fa))[0].astype(np.float64), read_mrc(str(fb))[0].astype(np.float64)
            d[f'half{h}_relrms'] = float(np.sqrt(np.mean((va - vb) ** 2)) / np.sqrt(np.mean(va ** 2)))
    res['bodies'][k] = d
print(json.dumps(res, indent=1))
