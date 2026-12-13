#!/usr/bin/env python3
"""H7-S7: split the driver mutex waits inside cudaMemcpyAsync by copy direction, size class and NVTX stage, and list
CUDA API counts per particle by stage (OSRT + CUDA + NVTX trace of one follower).
usage: memcpy_locks.py RANK.sqlite IT_LO IT_HI
"""
import sqlite3, collections, sys, bisect
db, it_lo, it_hi = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
c = sqlite3.connect(db)
S = dict(c.execute('select id, value from StringIds'))
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
rows = c.execute(f'select start, end, {txt}, globalTid from NVTX_EVENTS where eventType = 59 and end is not null').fetchall()
wins = sorted((s, e) for s, e, t, g in rows if t and t.startswith('iter ') and it_lo <= int(t.split()[1]) <= it_hi)
lo, hi = wins[0][0], wins[-1][1]
wst = [w[0] for w in wins]
def in_win(t):
    i = bisect.bisect_right(wst, t) - 1
    return i >= 0 and t <= wins[i][1]
stage = collections.defaultdict(list)
for s, e, t, g in rows:
    if t and not t.startswith('iter ') and in_win(s):
        stage[g].append((s, e, t))
workers = {g for g, rs in stage.items() if any(t.startswith('accDoExpectationOneParticle') for _, _, t in rs)}
nparts = sum(1 for g in workers for s, e, t in stage[g] if t.startswith('accDoExpectationOneParticle'))
seg = {}
for g in workers:
    rs = sorted(stage[g], key=lambda r: (r[0], -r[1]))
    pts = sorted({x for s, e, _ in rs for x in (s, e)})
    out = []; stack = []; j = 0
    for k in range(len(pts) - 1):
        a = pts[k]
        while j < len(rs) and rs[j][0] <= a:
            stack.append(rs[j]); j += 1
        stack = [r for r in stack if r[1] > a]
        out.append((a, pts[k + 1], stack[-1][2] if stack else None))
    seg[g] = ([o[0] for o in out], out)
def stage_at(g, t):
    starts, out = seg[g]
    i = bisect.bisect_right(starts, t) - 1
    if i < 0 or t >= out[i][1]:
        return '(no stage)'
    return (out[i][2] or '(no stage)').strip()
mc = {corr: (k, b) for corr, k, b in c.execute(f'select correlationId, copyKind, bytes from CUPTI_ACTIVITY_KIND_MEMCPY where start between {lo} and {hi + 5_000_000_000}')}
def bucket(b):
    for lim, name in [(4096, '<4K'), (65536, '4-64K'), (262144, '64-256K'), (1 << 20, '256K-1M'), (1 << 62, '>1M')]:
        if b < lim:
            return name
api = collections.defaultdict(list)
for nameId, corr, s, e, g in c.execute(f'select nameId, correlationId, start, end, globalTid from CUPTI_ACTIVITY_KIND_RUNTIME where start between {lo} and {hi}'):
    if g in workers and in_win(s):
        api[g].append((s, e, S.get(nameId, '?').split('_v')[0].replace('_ptsz', ''), corr))
for g in api:
    api[g].sort()
astart = {g: [x[0] for x in v] for g, v in api.items()}
# per-call classification
ncall = collections.Counter(); tcall = collections.Counter()
for g, v in api.items():
    for s, e, n, corr in v:
        key = n
        if n.startswith('cudaMemcpy'):
            k, b = mc.get(corr, (0, 0))
            key = f"{n} {({1: 'H2D', 2: 'D2H', 8: 'D2D'}.get(k, '?'))} {bucket(b)}"
        st = stage_at(g, s)
        ncall[(st, key)] += 1; tcall[(st, key)] += e - s
lockw = collections.Counter(); lockn = collections.Counter()
for g, s, e, nameId in c.execute(f'select globalTid, start, end, nameId from OSRT_API where start between {lo} and {hi}'):
    if g not in workers or not in_win(s):
        continue
    name = S.get(nameId, '?')
    if 'mutex' not in name and 'rwlock' not in name:
        continue
    v = api.get(g)
    if not v:
        continue
    i = bisect.bisect_right(astart[g], s) - 1
    if i < 0 or v[i][1] < e:
        continue
    cs, ce, n, corr = v[i]
    key = n
    if n.startswith('cudaMemcpy'):
        k, b = mc.get(corr, (0, 0))
        key = f"{n} {({1: 'H2D', 2: 'D2H', 8: 'D2D'}.get(k, '?'))} {bucket(b)}"
    st = stage_at(g, cs)
    lockw[(st, key, name.split('_')[-1] if 'pthread' in name else name)] += e - s; lockn[(st, key, name)] += 1
P = max(nparts, 1)
print(f'{len(workers)} workers, {nparts} particle-iterations (it{it_lo}-{it_hi})')
print('== lock waits inside CUDA calls by stage and call (ms per particle, waits per particle)')
for (st, key, ln), d in lockw.most_common(25):
    print(f'{d/1e6/P:7.3f} ms  {sum(n for (a, b, l), n in lockn.items() if a == st and b == key)/P:6.2f}/p  {ln:8s} {key:32s} [{st}]')
print('== calls per particle by call type (all stages): count/p, API ms/p')
agg_n = collections.Counter(); agg_t = collections.Counter()
for (st, key), n in ncall.items():
    agg_n[key] += n; agg_t[key] += tcall[(st, key)]
for key, n in agg_n.most_common(22):
    print(f'{n/P:7.2f}/p  {agg_t[key]/1e6/P:7.3f} ms/p  {key}')
