#!/usr/bin/env python3
"""I93 campaign table: table.py CAMPAIGN_DIR [--json OUT]. Per arm: wall, start-up, it1, it2, it3-10, it11-20, final,
teardown; then per base arm the mean and every pair's difference against the arm named by --ref (default N21)."""
import sys, os, json, glob, statistics as st

d = sys.argv[1]
ref = sys.argv[sys.argv.index('--ref') + 1] if '--ref' in sys.argv else 'N21'
rows = {}
for f in sorted(glob.glob(os.path.join(d, '*', 'summary.json'))):
    s = json.load(open(f)); p = s['per_iter']
    sm = lambda a, b: round(sum(p.get(str(i), 0) for i in range(a, b + 1)), 2)
    rows[os.path.basename(os.path.dirname(f))] = dict(wall=s['wall'], startup=s['startup'], it1=p.get('1'), it2=p.get('2'),
        it3_10=sm(3, 10), it11_20=sm(11, 20), final=p.get('final'), teardown=s['teardown'], masked=s.get('masked'), exit=s['exit'])
cols = ['wall', 'startup', 'it1', 'it2', 'it3_10', 'it11_20', 'final', 'teardown', 'masked', 'exit']
print('| arm | ' + ' | '.join(cols) + ' |'); print('|---' * (len(cols) + 1) + '|')
for k, v in rows.items():
    print(f'| {k} | ' + ' | '.join(str(v[c]) for c in cols) + ' |')
base = {}
for k, v in rows.items():
    base.setdefault(k.split('.')[0], []).append(v)
print()
print('| base arm | n | ' + ' | '.join(c for c in cols[:8]) + ' |'); print('|---' * 10 + '|')
for k, vs in base.items():
    print(f'| {k} | {len(vs)} | ' + ' | '.join(str(round(st.mean(x[c] for x in vs), 2)) if all(x[c] is not None for x in vs) else '-' for c in cols[:8]) + ' |')
if ref in base:
    print(f'\npaired differences vs {ref}.r (same round):')
    for k in base:
        if k == ref: continue
        for r in (1, 2, 3):
            a, b = rows.get(f'{k}.{r}'), rows.get(f'{ref}.{r}')
            if a and b:
                df = lambda c: (a[c] - b[c]) if a[c] is not None and b[c] is not None else float('nan')
                print(f'  {k}.{r} - {ref}.{r}: wall {df("wall"):+.1f} s, start-up {df("startup"):+.2f} s, it2 {df("it2"):+.2f} s, final {df("final"):+.2f} s')
if '--json' in sys.argv:
    json.dump(rows, open(sys.argv[sys.argv.index('--json') + 1], 'w'), indent=1)
