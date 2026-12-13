#!/usr/bin/env python3
"""Per-follower GPU attribution from P1 nsys sqlite exports: kernel shares, busy union, memcpy, sync APIs."""
import collections, json, sqlite3, sys
from pathlib import Path

def union(iv):
    iv.sort(); tot = 0; cs = ce = None
    for s, e in iv:
        if cs is None or s > ce:
            if cs is not None: tot += ce - cs
            cs, ce = s, e
        else: ce = max(ce, e)
    return tot + (ce - cs if cs is not None else 0)

def rank(path):
    c = sqlite3.connect(path)
    S = dict(c.execute('select id,value from StringIds'))
    tabs = {r[0] for r in c.execute("select name from sqlite_master where type='table'")}
    k = c.execute('select start,end,shortName from CUPTI_ACTIVITY_KIND_KERNEL').fetchall()
    if not k: return None
    span0 = min(s for s, _, _ in k); span1 = max(e for _, e, _ in k)
    per = collections.Counter(); cnt = collections.Counter()
    for s, e, n in k: per[S[n]] += e - s; cnt[S[n]] += 1
    m = c.execute('select start,end,bytes,copyKind from CUPTI_ACTIVITY_KIND_MEMCPY').fetchall() if 'CUPTI_ACTIVITY_KIND_MEMCPY' in tabs else []
    ms = c.execute('select start,end from CUPTI_ACTIVITY_KIND_MEMSET').fetchall() if 'CUPTI_ACTIVITY_KIND_MEMSET' in tabs else []
    busy_k = union([(s, e) for s, e, _ in k]); busy_all = union([(s, e) for s, e, _ in k] + [(s, e) for s, e, *_ in m] + list(ms))
    api = collections.Counter(); apin = collections.Counter()
    if 'CUPTI_ACTIVITY_KIND_RUNTIME' in tabs:
        for s, e, n in c.execute('select start,end,nameId from CUPTI_ACTIVITY_KIND_RUNTIME'):
            api[S[n]] += e - s; apin[S[n]] += 1
    ktot = sum(per.values())
    return {'span_s': (span1 - span0) / 1e9, 'kernel_sum_s': ktot / 1e9, 'gpu_busy_kernels': busy_k / (span1 - span0),
            'gpu_busy_any': busy_all / (span1 - span0), 'kernel_launches': sum(cnt.values()),
            'memcpy_s': sum(e - s for s, e, *_ in m) / 1e9, 'memcpy_n': len(m), 'memcpy_GB': sum(b for _, _, b, _ in m) / 1e9,
            'top_kernels': [(n, round(t / 1e9, 2), round(100 * t / ktot, 1), cnt[n]) for n, t in per.most_common(14)],
            'top_api': [(n, round(t / 1e9, 2), apin[n]) for n, t in api.most_common(10)]}

out = {p.stem: rank(str(p)) for p in sorted(Path(sys.argv[1]).glob('r*.sqlite'))}
print(json.dumps(out, indent=1))
