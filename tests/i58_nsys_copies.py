#!/usr/bin/env python3
"""I58: nsys sqlite summary of transfers: pageable share, cudaMemcpyAsync API time, by kind and memory kind.
Usage: i58_nsys_copies.py prof.sqlite [label]"""
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); lab = sys.argv[2] if len(sys.argv) > 2 else sys.argv[1]
K = {1: 'H2D', 2: 'D2H', 8: 'D2D', 3: 'H2A?'}; M = {0: 'pageable', 1: 'pinned', 2: 'device', 3: 'array'}
print(f'== {lab}')
rows = c.execute("""select copyKind, srcKind, dstKind, count(*), sum(bytes), sum(end-start) from CUPTI_ACTIVITY_KIND_MEMCPY group by 1,2,3""").fetchall()
for k in (1, 2):
    sel = [r for r in rows if r[0] == k]
    n = sum(r[3] for r in sel); b = sum(r[4] for r in sel)
    hostkind = (lambda r: r[1]) if k == 1 else (lambda r: r[2])
    pg_n = sum(r[3] for r in sel if hostkind(r) == 0); pg_b = sum(r[4] for r in sel if hostkind(r) == 0)
    print(f'{K[k]}: calls={n} MB={b/1e6:.1f} pageable calls={pg_n} ({100*pg_n/max(n,1):.1f}%) pageable MB={pg_b/1e6:.1f} ({100*pg_b/max(b,1):.1f}%)  gpu_ms={sum(r[5] for r in sel)/1e6:.1f}')
api = c.execute("""select s.value, count(*), sum(r.end-r.start) from CUPTI_ACTIVITY_KIND_RUNTIME r join StringIds s on s.id=r.nameId group by 1 order by 3 desc""").fetchall()
tot = sum(a[2] for a in api)
for name, n, t in api[:10]:
    print(f'  API {name:40s} n={n:7d} ms={t/1e6:8.1f} share={100*t/tot:5.1f}%')
ma = [a for a in api if a[0].startswith('cudaMemcpyAsync')]
print(f'cudaMemcpyAsync total: n={sum(a[1] for a in ma)} ms={sum(a[2] for a in ma)/1e6:.1f} share={100*sum(a[2] for a in ma)/tot:.1f}% of CUDA API time ({tot/1e6:.1f} ms)')
ker = c.execute('select sum(end-start) from CUPTI_ACTIVITY_KIND_KERNEL').fetchone()[0]
print(f'kernel_ms={ker/1e6:.1f}')
