#!/usr/bin/env python3
"""I93 Phase 0 transfer census: memcpy_census.py PROF.sqlite [MIN_MB]
Large memcpys (>= MIN_MB, default 1) of the profiled rank grouped by (direction, host memory kind, bytes), with count,
total device ms, total API ms (the runtime call that issued it) and the API name; sorted by API ms. Sizes identify the
sites: projector data (16 B/voxel), symmetrise/reconstruct data (16 B) + weight (8 B), real-space maps (8 B)."""
import sqlite3, sys
from collections import defaultdict

db, mn = sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 1.
c = sqlite3.connect(db)
kinds = {r[0]: r[1] for r in c.execute('select id, label from ENUM_CUDA_MEMCPY_OPER')} if c.execute(
    "select count(*) from sqlite_master where name='ENUM_CUDA_MEMCPY_OPER'").fetchone()[0] else {}
mem = {r[0]: r[1] for r in c.execute('select id, label from ENUM_CUDA_MEM_KIND')} if c.execute(
    "select count(*) from sqlite_master where name='ENUM_CUDA_MEM_KIND'").fetchone()[0] else {}
names = {r[0]: r[1] for r in c.execute('select id, value from StringIds')}
api = {}
for cid, s, e, nid in c.execute('select correlationId, start, end, nameId from CUPTI_ACTIVITY_KIND_RUNTIME'):
    api[cid] = (e - s, names.get(nid, '?'))
g = defaultdict(lambda: [0, 0., 0., set()])
tot = defaultdict(float)
for ck, sk, dk, b, s, e, cid in c.execute('select copyKind, srcKind, dstKind, bytes, start, end, correlationId from CUPTI_ACTIVITY_KIND_MEMCPY'):
    d = kinds.get(ck, str(ck)).replace('CUDA_MEMCPY_OPER_', '')
    tot[d] += (e - s) / 1e6
    if b < mn * 2**20:
        continue
    hk = mem.get(sk if 'DTOH' not in d.upper() else dk, '?').replace('CUDA_MEMOPR_MEMORY_KIND_', '')
    a = api.get(cid, (0, '?'))
    k = (d, hk, b)
    g[k][0] += 1; g[k][1] += (e - s) / 1e6; g[k][2] += a[0] / 1e6; g[k][3].add(a[1].split('_v')[0])
print('all memcpys, device ms by kind:', {k: round(v, 1) for k, v in tot.items()})
print(f'{"dir":8} {"host":10} {"MiB":>8} {"n":>4} {"dev ms":>8} {"api ms":>8}  api')
for k, v in sorted(g.items(), key=lambda kv: -kv[1][2]):
    print(f'{k[0]:8} {k[1]:10} {k[2] / 2**20:8.1f} {v[0]:4d} {v[1]:8.1f} {v[2]:8.1f}  {",".join(sorted(v[3]))}')
