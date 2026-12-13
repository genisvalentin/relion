#!/usr/bin/env python3
"""D4 mover checks: row-wise comparison of the particles tables of two RELION data.star files (same particle order).
Usage: d4m_cmp.py A.star B.star [--mod K --res r1,r2,...] [--json out.json]
  --mod K --res ...: restrict to rows i with i % K in the residue list (row index in file order, 0-based).
Prints per column: rows whose value string differs, max/median abs difference (numeric columns), and the number of
particles whose pose (rot, tilt, psi, origin x/y) differs."""
import sys, json, argparse, statistics


def table(p):
    lines = open(p).read().split('\n'); i = 0
    while not lines[i].startswith('data_particles'): i += 1
    cols = []; rows = []
    for l in lines[i:]:
        if l.startswith('_rln'): cols.append(l.split()[0]); continue
        if cols and l.strip() and not l.startswith('loop_') and not l.startswith('#'): rows.append(l.split())
    return cols, rows


ap = argparse.ArgumentParser()
ap.add_argument('a'); ap.add_argument('b')
ap.add_argument('--mod', type=int, default=0); ap.add_argument('--res', default='')
ap.add_argument('--json', default='')
args = ap.parse_args()
ca, ra = table(args.a); cb, rb = table(args.b)
assert len(ra) == len(rb), (len(ra), len(rb))
idx = list(range(len(ra)))
if args.mod:
    res = {int(x) for x in args.res.split(',')}
    idx = [i for i in idx if i % args.mod in res]
common = [c for c in ca if c in cb]
out = {'rows': len(idx), 'columns': {}}
for c in common:
    ka, kb = ca.index(c), cb.index(c)
    nd = 0; diffs = []
    for i in idx:
        x, y = ra[i][ka], rb[i][kb]
        if x != y:
            nd += 1
        try:
            diffs.append(abs(float(x) - float(y)))
        except ValueError:
            pass
    d = {'n_diff': nd}
    if diffs:
        d['max_abs'] = max(diffs); d['median_abs'] = statistics.median(diffs)
    out['columns'][c] = d
pose = ['_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi', '_rlnOriginXAngst', '_rlnOriginYAngst']
kp = [(ca.index(c), cb.index(c)) for c in pose if c in ca and c in cb]
out['pose_differs'] = sum(1 for i in idx if any(ra[i][x] != rb[i][y] for x, y in kp))
ang = [(ca.index(c), cb.index(c)) for c in pose[:3]]
out['angles_differ'] = sum(1 for i in idx if any(ra[i][x] != rb[i][y] for x, y in ang))
print(f"{args.a}\n  vs {args.b}\n  rows={len(idx)} pose_differs={out['pose_differs']} angles_differ={out['angles_differ']}")
for c, d in out['columns'].items():
    if d['n_diff'] or c in ('_rlnD4MoverStreak',):
        extra = f" max_abs={d['max_abs']:.6g} median_abs={d['median_abs']:.6g}" if 'max_abs' in d else ''
        print(f"  {c}: n_diff={d['n_diff']}{extra}")
if args.json:
    json.dump(out, open(args.json, 'w'), indent=1)
