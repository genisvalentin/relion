#!/usr/bin/env python3
"""Device-level GPU busy union across followers' nsys SQLite exports (one process each, same device).

usage: device_union.py A.sqlite B.sqlite [...]
Aligns each export to absolute time (TARGET_INFO_SESSION_START_TIME + relative timestamps), merges kernel, memcpy and
memset intervals of all processes, and reports the union over the common span of the processes' kernel activity
(first to last kernel present in every file), plus each process's own union in the same span.
"""
import sqlite3, sys


def intervals(db):
    c = sqlite3.connect(db)
    t0 = c.execute('select utcEpochNs from TARGET_INFO_SESSION_START_TIME').fetchone()[0]
    iv = []
    for tab in ('CUPTI_ACTIVITY_KIND_KERNEL', 'CUPTI_ACTIVITY_KIND_MEMCPY', 'CUPTI_ACTIVITY_KIND_MEMSET'):
        try:
            iv += [(s + t0, e + t0) for s, e in c.execute(f'select start, end from {tab} where end > start and end - start < 5000000000')]
        except sqlite3.OperationalError:
            pass
    iv.sort()
    return iv


def union(iv, lo, hi):
    tot, cs, ce = 0, None, None
    for s, e in iv:
        s, e = max(s, lo), min(e, hi)
        if e <= s:
            continue
        if cs is None:
            cs, ce = s, e
        elif s <= ce:
            ce = max(ce, e)
        else:
            tot += ce - cs
            cs, ce = s, e
    if cs is not None:
        tot += ce - cs
    return tot


ivs = [intervals(db) for db in sys.argv[1:]]
lo = max(iv[0][0] for iv in ivs)
hi = min(max(e for _, e in iv) for iv in ivs)
span = hi - lo
allv = sorted(x for iv in ivs for x in iv)
print(f'common span {span*1e-9:.1f} s; device union {union(allv, lo, hi)*1e-9:.1f} s ({100*union(allv, lo, hi)/span:.1f}%)')
for db, iv in zip(sys.argv[1:], ivs):
    print(f'  {db}: own union {union(iv, lo, hi)*1e-9:.1f} s ({100*union(iv, lo, hi)/span:.1f}%)')
