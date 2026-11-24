#!/usr/bin/env python3
"""Check I47 smoke reports: recompute-every-hit parity under both retentions and retirement rows."""
import json, sys
from pathlib import Path

def kv(path):
    return {k: int(v) for k, v in (l.split() for l in path.read_text().splitlines())}

R = Path(sys.argv[1]); res = {}
for arm, active in (('all-diag', 0), ('active-diag', 1)):
    rows = []
    for rank in (1, 2):
        r = kv(R / arm / 'reports' / f'cache-rank{rank}.txt')
        assert r['complete'] == 1 and r['mismatches'] == 0 and r['compared'] == r['hits'] > 0, (arm, rank, r)
        assert r['retention_active'] == active, (arm, rank, r)
        assert r['key_cap'] == r['byte_cap'] == r['allocation'] == r['different_size'] == 0, (arm, rank, r)
        assert r['eligible'] == r['hits'] + r['inserted'] + r['raced'], (arm, rank, r)
        if not active:
            assert r['retired_keys'] == 0, r
        rows.append(r)
    res[arm] = rows
assert sum(r['eligible'] for r in res['all-diag']) == sum(r['eligible'] for r in res['active-diag']) == 600, res
grid = {}
for rank in (1, 2):
    lines = [l.split('\t') for l in (R / 'active-grid/reports' / f'cache-grid-rank{rank}.tsv').read_text().splitlines()]
    its = [l for l in lines if l[0] == 'iteration']; ret = [l for l in lines if l[0] == 'retired']
    assert ['complete', '1'] in lines and len(its) == len(ret) == 3, (rank, lines)
    grid[rank] = {'grids': sorted({tuple(l[3:7]) for l in lines if l[0] == 'grid'}),
                  'retired': [list(map(int, l[1:])) for l in ret], 'iterations': [list(map(int, l[1:])) for l in its]}
print(json.dumps({'diag': res, 'grid': grid}, indent=1))
