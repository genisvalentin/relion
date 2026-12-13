#!/usr/bin/env python3
"""Audit the complete child inventory and cutoff gaps in G3/L5 fixture captures."""
import json
from pathlib import Path
import sys
import numpy as np

ROOT = Path(sys.argv[1])
for fixture in ('G3', 'L5'):
    root = ROOT/fixture
    rows = []
    for f in sorted((root/'fine').glob('r*_it*_h*_p*.json')):
        meta = json.loads(f.read_text())
        nc = meta['directions']*meta['psi']*meta['translations']
        child_count = meta['rot_children']*meta['trans_children']
        got = np.fromfile(f.with_suffix('.hidden.u64'), '<u8')
        coarse = np.fromfile(root/'coarse'/(f.stem+'.significant.u8'), 'u1')
        assert coarse.size == nc and np.all(coarse < 2)
        parents = np.flatnonzero(coarse)
        expected = (parents[:, None]*child_count+np.arange(child_count)[None, :]).ravel()
        assert got.size == meta['count'] and np.array_equal(np.sort(got), expected), f
        w = np.fromfile(f.with_suffix('.weight.f32'), '<f4').astype(float)
        assert w.size == got.size and np.all(np.isfinite(w)) and np.max(w) > 0
        removed = w[(w > 0) & (w < meta['cutoff'])]
        retained = w[w >= meta['cutoff']]
        top = np.sort(w[w > 0])
        rows.append(dict(call=f.stem, parents=parents.size, children=got.size,
                         cutoff_log_gap=float(np.log(retained.min()/removed.max())) if removed.size else None,
                         best_two_log_gap=float(np.log(top[-1]/top[-2])) if top.size >= 2 else None))
    assert len(rows) == 8, (fixture, rows)
    print(json.dumps(dict(fixture=fixture, complete_child_inventory=len(rows), calls=rows)))
