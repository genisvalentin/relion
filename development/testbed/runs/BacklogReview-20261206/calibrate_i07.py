#!/usr/bin/env python3
"""I07: same-image historical H0 control vs iteration-20 input state, on 50 job019 particles."""
import csv
import json
from pathlib import Path
import sys

import numpy as np

T = Path('/opt/relion-opt-tools/testbed')
H = T / 'phaseM/h0'
sys.path.insert(0, str(H))
import selfcheck as sc

DATA = Path('/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults')
JOB = DATA / 'Refine3D/job019'
out = Path(sys.argv[1])
out.mkdir(exist_ok=False)
final = sc.load_particles(str(JOB / 'run_data.star'))
prev = sc.load_particles(str(JOB / 'run_it020_data.star'))
lookup = {name: i for i, name in enumerate(prev['image_name'])}
assert len(lookup) == len(prev['image_name']) == len(final['image_name'])
assert len(set(final['image_name'])) == len(lookup)
ids = np.concatenate([np.flatnonzero(final['subset'] == s)[:25] for s in (1, 2)])
assert len(ids) == 50
control = sc.load_model(str(JOB / 'run_model.star'))
models = {s: sc.load_model(str(JOB / f'run_it020_half{s}_model.star')) for s in (1, 2)}
size, order = 256, 6
assert all(m['ori_size'] == 256 for m in [control, *models.values()])
grid = sc.build_local_grid(order, 1, 0.9375, 0.746719, 1.120078, final['apix'], size, sym='D2')
rows = []
for s in (1, 2):
    vol, _ = sc.r.read_mrc(str(JOB / f'run_it020_half{s}_class001.mrc'))
    proj = sc.r.Projector(vol, ori_size=control['ori_size'], padding_factor=2.0)
    proj.initialise_data(size)
    proj.free_fft()
    for i in ids[final['subset'][ids] == s]:
        image = final['image_name'][i]
        j = lookup[image]
        assert prev['subset'][j] == s
        assert prev['apix'] == final['apix']
        for k in ('defU', 'defV', 'defAng', 'group'):
            assert prev[k][j] == final[k][i]
        row = {'image': str(image), 'half': s, 'relion_pmax': float(final['pmax'][i])}
        exact = sc.pose_matrix(*(float(final[k][i]) for k in ('rot', 'tilt', 'psi')))
        for name, d, idx, model in [('legacy', final, i, control), ('it020_state', prev, j, models[s])]:
            x, c, minv, scale, sd, truth = sc.prepare_particle(d, model, idx, size, str(DATA))
            r = sc.local_search(proj, x, c, minv, scale, sd, truth, grid, model, size, d['apix'])
            row[name + '_pmax'] = float(r['pmax'])
            pose = sc.pose_matrix(r['rot'], r['tilt'], r['psi'])
            row[name + '_err_deg'] = float(sc.r.d2_angular_distance(pose, exact))
        rows.append(row)
    print('completed half', s, 'cumulative n', len(rows), flush=True)
    del proj, vol


def rank(v):
    # Spearman uses average ranks for ties.
    return np.array([np.sum(v < x) + (np.sum(v == x) - 1) / 2 for x in v])


with (out / 'particles.csv').open('w') as f:
    w = csv.DictWriter(f, fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)
ref = np.array([r['relion_pmax'] for r in rows])
summary = {'n': len(rows), 'relion_median_pmax': float(np.median(ref)), 'arms': {}}
for name in ('legacy', 'it020_state'):
    p = np.array([r[name + '_pmax'] for r in rows]); e = np.array([r[name + '_err_deg'] for r in rows])
    assert np.isfinite(p).all() and np.isfinite(e).all() and np.std(p) > 0
    summary['arms'][name] = {'median_pmax': float(np.median(p)), 'mean_abs_pmax_error': float(np.mean(abs(p-ref))),
                             'spearman': float(np.corrcoef(rank(p), rank(ref))[0, 1]),
                             'within_0.9375_deg': int(np.sum(e <= 0.9375)), 'median_pose_error_deg': float(np.median(e))}
text = json.dumps(summary, indent=2, allow_nan=False)
(out / 'summary.json').write_text(text + '\n')
print(text)
