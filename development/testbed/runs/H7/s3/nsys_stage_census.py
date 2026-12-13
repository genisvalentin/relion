#!/usr/bin/env python3
"""Per-stage round-trip census of one rank's nsys SQLite export (H7-S3 design metric).

usage: nsys_stage_census.py RANK.sqlite [IT_LO IT_HI]

Needs a run with RELION_NVTX_STAGES=1 (acc_stage_timer scopes emit NVTX push/pop ranges on the worker threads,
`iter NNN` ranges on the follower main thread around expectation()). Every CUDA runtime call on a worker thread is
attributed to the innermost enclosing stage range on the same thread. Reports per particle (count of
`accDoExpectationOneParticle(total)` ranges in the window): API calls, kernel launches, D2H copies by size class
with their host-blocking API time, stream syncs, and the stage's own wall time.
"""
import sqlite3, collections, sys, bisect

db = sys.argv[1]
it_lo, it_hi = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 3 else (None, None)
c = sqlite3.connect(db)
S = dict(c.execute('select id,value from StringIds').fetchall())
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
rows = c.execute(f'select start, end, {txt}, globalTid from NVTX_EVENTS where eventType = 59 and end is not null').fetchall()
iters = sorted((s, e, int(t.split()[1])) for s, e, t, g in rows if t and t.startswith('iter '))
if it_lo is not None:
    wins = [(s, e) for s, e, i in iters if it_lo <= i <= it_hi]
else:
    wins = [(s, e) for s, e, i in iters]
if not wins:
    sys.exit('no iteration ranges in window')
lo, hi = min(w[0] for w in wins), max(w[1] for w in wins)
def in_win(t):
    return any(s <= t <= e for s, e in wins)
stage = collections.defaultdict(list)       # tid -> [(start, end, name)]
for s, e, t, g in rows:
    if t and not t.startswith('iter ') and lo <= s <= hi and in_win(s):
        stage[g].append((s, e, t))
nparts = sum(1 for g in stage for s, e, t in stage[g] if t.startswith('accDoExpectationOneParticle'))
mc = {corr: (k, b) for corr, k, b in c.execute(
    f'select correlationId, copyKind, bytes from CUPTI_ACTIVITY_KIND_MEMCPY where start between {lo} and {hi + 5_000_000_000}')}
def bucket(b):
    for lim, name in [(4096, '<4K'), (65536, '4-64K'), (262144, '64-256K'), (1 << 20, '256K-1M'), (1 << 62, '>1M')]:
        if b < lim:
            return name
calls = collections.defaultdict(list)      # tid -> [(start, end, name, corr)]
for nameId, corr, s, e, g in c.execute(
        f'select nameId, correlationId, start, end, globalTid from CUPTI_ACTIVITY_KIND_RUNTIME where start between {lo} and {hi} and end - start between 0 and 5000000000'):
    if g in stage:
        calls[g].append((s, e, S.get(nameId, '?').split('_v')[0], corr))
agg = collections.defaultdict(lambda: collections.Counter())
tim = collections.defaultdict(lambda: collections.Counter())
own = collections.Counter(); ncalls_stage = collections.Counter()
for g, rs in stage.items():
    rs.sort(key=lambda r: (r[0], -r[1]))
    cs = sorted(calls.get(g, []))
    starts = [r[0] for r in rs]
    # innermost containing range: scan with a stack over merged events
    ev = [(r[0], 0, i) for i, r in enumerate(rs)] + [(x[0], 1, j) for j, x in enumerate(cs)]
    ev.sort()
    stack = []
    for t, kind, idx in ev:
        while stack and rs[stack[-1]][1] < t:
            stack.pop()
        if kind == 0:
            stack.append(idx)
            continue
        if not stack:
            continue
        name = rs[stack[-1]][2]
        s, e, api, corr = cs[idx]
        a = agg[name]; tm = tim[name]
        a['api'] += 1; tm['api'] += (e - s) / 1e9
        if api.startswith('cudaLaunchKernel'):
            a['launch'] += 1
        elif api.startswith('cudaMemcpy'):
            k, b = mc.get(corr, (0, 0))
            key = {1: 'H2D', 2: 'D2H', 8: 'D2D'}.get(k, '?') + ' ' + bucket(b)
            a[key] += 1; tm[key] += (e - s) / 1e9
        elif api.startswith('cudaStreamSynchronize') or api.startswith('cudaDeviceSynchronize') or api.startswith('cudaEventSynchronize'):
            a['sync'] += 1; tm['sync'] += (e - s) / 1e9
        elif api.startswith('cudaEventQuery'):
            a['evquery'] += 1
    for s, e, t in rs:
        own[t] += (e - s) / 1e9; ncalls_stage[t] += 1
print(f'window iterations {it_lo}-{it_hi}: {nparts} particles on this rank')
keys = ['api', 'launch', 'sync', 'D2H <4K', 'D2H 4-64K', 'D2H 64-256K', 'D2H 256K-1M', 'H2D <4K', 'H2D 4-64K', 'H2D 64-256K', 'H2D 256K-1M', 'evquery']
print('%-42s %9s %7s' % ('stage (innermost)', 'wall/p ms', 'calls/p') + ''.join(' %12s' % k for k in keys))
for name in sorted(own, key=lambda n: -own[n]):
    a = agg[name]; tm = tim[name]
    line = '%-42s %9.3f %7.2f' % (name[:42], own[name] / max(nparts, 1) * 1e3, ncalls_stage[name] / max(nparts, 1))
    for k in keys:
        n = a[k] / max(nparts, 1)
        line += ' %12s' % ('' if a[k] == 0 else ('%.2f' % n if k in ('api', 'launch', 'evquery') else '%.2f/%.2fms' % (n, tm[k] / max(nparts, 1) * 1e3)))
    print(line)
tot = collections.Counter(); tt = collections.Counter()
for name in agg:
    tot.update(agg[name]); tt.update(tim[name])
print('TOTAL per particle: ' + ', '.join('%s %.2f (%.2f ms)' % (k, tot[k] / max(nparts, 1), tt[k] / max(nparts, 1) * 1e3) for k in keys if tot[k]))
