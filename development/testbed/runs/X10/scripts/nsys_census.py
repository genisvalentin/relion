#!/usr/bin/env python3
"""Round-trip census of one rank's nsys SQLite export (X10 / H7 metric).

usage: nsys_census.py RANK.sqlite N_PARTICLE_ITERATIONS [T_LO_S T_HI_S]
Reports per particle-iteration: CUDA API calls and thread-s by API, memcpy by direction and size with
API (host-blocking) time, GPU copy time and queue delay (GPU start - API start), and kernels by duration class.
Records with durations < 0 or > 5 s are dropped (corrupt CUPTI records exist in some exports).
Time window is relative to the first sane kernel start. Traced runs inflate API time (v7 BG: +12% app time).
"""
import sqlite3, collections, sys
db, NP = sys.argv[1], float(sys.argv[2])
c = sqlite3.connect(db)
S = dict(c.execute('select id,value from StringIds').fetchall())
T0 = c.execute("select min(start) from CUPTI_ACTIVITY_KIND_KERNEL where end-start between 0 and 5e9").fetchone()[0]
lo, hi = (T0 + float(sys.argv[3]) * 1e9, T0 + float(sys.argv[4]) * 1e9) if len(sys.argv) > 4 else (0, 1 << 62)
W = f" and start between {lo} and {hi} and end-start between 0 and 5e9"
def bucket(b):
    for lim, name in [(4096, '<4K'), (65536, '4-64K'), (262144, '64-256K'), (1 << 20, '256K-1M'), (1 << 62, '>1M')]:
        if b < lim: return name
mc = {corr: (k, b, s, e) for corr, k, b, s, e in c.execute(f"select correlationId,copyKind,bytes,start,end from CUPTI_ACTIVITY_KIND_MEMCPY where 1=1{W}")}
api = collections.defaultdict(lambda: [0, 0.]); cp = collections.defaultdict(lambda: [0, 0., 0., 0.])
for nameId, corr, s, e in c.execute(f"select nameId,correlationId,start,end from CUPTI_ACTIVITY_KIND_RUNTIME where 1=1{W}"):
    n = S.get(nameId, '?').split('_v')[0]
    a = api[n]; a[0] += 1; a[1] += (e - s) / 1e9
    if n.startswith('cudaMemcpyAsync') and corr in mc:
        k, b, gs, ge = mc[corr]
        x = cp[({1: 'H2D', 2: 'D2H', 8: 'D2D'}.get(k, str(k)), bucket(b))]
        x[0] += 1; x[1] += (e - s) / 1e9; x[2] += (ge - gs) / 1e9; x[3] += max(0, gs - s) / 1e9
tot = sum(v[1] for v in api.values()); calls = sum(v[0] for v in api.values())
print(f"API: {calls/NP:.0f} calls/particle, {tot:.1f} thread-s")
for n, (k, t) in sorted(api.items(), key=lambda x: -x[1][1])[:12]:
    print(f"  {n:34s} {k/NP:7.1f}/particle {t:8.2f} s  mean {1e6*t/max(k,1):8.1f} us")
print("memcpy: dir size  per-particle  API thread-s  GPU copy s  queue delay s")
for k, (n, a, g, q) in sorted(cp.items(), key=lambda x: -x[1][1]):
    print(f"  {k[0]:4s} {k[1]:8s} {n/NP:6.1f} {a:10.2f} {g:10.2f} {q:10.2f}")
kb = collections.defaultdict(lambda: [0, 0.])
for (dt,) in c.execute(f"select end-start from CUPTI_ACTIVITY_KIND_KERNEL where 1=1{W}"):
    k = '<10us' if dt < 1e4 else '10-50us' if dt < 5e4 else '50-500us' if dt < 5e5 else '>=0.5ms'
    kb[k][0] += 1; kb[k][1] += dt / 1e9
print("kernels:", {k: (round(v[0] / NP, 1), round(v[1], 1)) for k, v in sorted(kb.items())}, "(per particle, sum s)")
