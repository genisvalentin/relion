#!/usr/bin/env python3
"""Kernel device time by name over a whole nsys sqlite (all iterations): ktime.py PROF.sqlite [TOP]
Prints the top kernels by total device ms, count and mean us."""
import sqlite3, sys
from collections import defaultdict
c = sqlite3.connect(sys.argv[1]); top = int(sys.argv[2]) if len(sys.argv) > 2 else 12
names = {r[0]: r[1] for r in c.execute('select id, value from StringIds')}
g = defaultdict(lambda: [0, 0.])
for nid, s, e in c.execute('select shortName, start, end from CUPTI_ACTIVITY_KIND_KERNEL'):
    n = names.get(nid, '?'); g[n][0] += 1; g[n][1] += (e - s) / 1e6
tot = sum(v[1] for v in g.values())
print(f'KTIME total kernel device ms {tot:.1f}')
for n, v in sorted(g.items(), key=lambda kv: -kv[1][1])[:top]:
    print(f'KTIME {n[:60]:60} n {v[0]:7d} ms {v[1]:9.1f} mean_us {1e3 * v[1] / v[0]:8.1f}')
