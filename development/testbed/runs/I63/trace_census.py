#!/usr/bin/env python3
"""I63 trace census of one follower's nsys SQLite export (census build, RELION_NVTX_STAGES=1).

usage: trace_census.py RANK.sqlite OUT.json

Per `iter NNN` range (the follower's expectation()): the particle-loop span (first to last
`accDoExpectationOneParticle(total)` range), the GPU-busy union of kernels, copies and memsets inside it, and a
fair-share split of that union (every instant divided equally among the activities running then) by
(body, stage) of the launching thread and by kernel name. A GPU activity is attributed through its runtime API call
(correlationId) to the innermost NVTX stage range and the enclosing `body N` range on the calling thread at launch.
Also: copy bytes by direction and (body, stage), API calls per (body, stage), and host time per innermost range.
Records with end < start or durations >= 5 s are dropped (corrupt CUPTI records exist).
"""
import bisect, collections, json, os, sqlite3, sys

db, out = sys.argv[1], sys.argv[2]
if not os.path.exists(db):
    sys.exit('missing ' + db)
c = sqlite3.connect(db)
S = dict(c.execute('select id, value from StringIds'))
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
rows = c.execute(f'select start, end, {txt}, globalTid from NVTX_EVENTS where end is not null and end >= start').fetchall()
iters = sorted((s, e, int(t.split()[1]), g) for s, e, t, g in rows if t and t.startswith('iter '))
byth = collections.defaultdict(list)
for s, e, t, g in rows:
    if t and not t.startswith('iter '):
        byth[g].append((s, e, t))
for g in byth:
    byth[g].sort(key=lambda r: (r[0], -r[1]))

api = collections.defaultdict(list)   # tid -> [(start, corr, name)]
corr_api = {}
for nameId, corr, s, e, g in c.execute('select nameId, correlationId, start, end, globalTid from CUPTI_ACTIVITY_KIND_RUNTIME '
                                       'where end >= start and end - start < 5000000000'):
    nm = S.get(nameId, '?').split('_v')[0]
    api[g].append((s, corr, nm, e))
for g in api:
    api[g].sort()

# attribute every API call to (body, innermost stage) with a stack sweep per thread
attr = {}            # corr -> (body, stage)
api_count = collections.Counter()
for g, calls in api.items():
    rs = byth.get(g, [])
    ev = [(r[0], 0, i) for i, r in enumerate(rs)] + [(x[0], 1, j) for j, x in enumerate(calls)]
    ev.sort()
    stack = []
    for t, kind, idx in ev:
        while stack and rs[stack[-1]][1] < t:
            stack.pop()
        if kind == 0:
            stack.append(idx)
            continue
        body, stage = 'none', 'outside stages'
        for k in reversed(stack):
            n = rs[k][2]
            if n.startswith('body '):
                body = n.split()[1]
                break
        for k in reversed(stack):
            n = rs[k][2]
            if not n.startswith('body '):
                stage = n.strip()
                break
        s, corr, nm, e = calls[idx]
        attr[corr] = (body, stage)
        api_count[(body, stage, nm)] += 1

acts = []   # (start, end, label, body, stage, bytes, kind)
for s, e, nid, corr in c.execute('select start, end, shortName, correlationId from CUPTI_ACTIVITY_KIND_KERNEL '
                                 'where end >= start and end - start < 5000000000'):
    b, st = attr.get(corr, ('?', '?'))
    acts.append((s, e, S.get(nid, str(nid)), b, st, 0, 'kernel'))
kinds = {1: 'H2D', 2: 'D2H', 8: 'D2D', 10: 'P2P'}
for s, e, k, by, corr in c.execute('select start, end, copyKind, bytes, correlationId from CUPTI_ACTIVITY_KIND_MEMCPY '
                                   'where end >= start and end - start < 5000000000'):
    b, st = attr.get(corr, ('?', '?'))
    acts.append((s, e, '[memcpy %s]' % kinds.get(k, str(k)), b, st, by, kinds.get(k, str(k))))
try:
    for s, e, corr in c.execute('select start, end, correlationId from CUPTI_ACTIVITY_KIND_MEMSET where end >= start and end - start < 5000000000'):
        b, st = attr.get(corr, ('?', '?'))
        acts.append((s, e, '[memset]', b, st, 0, 'memset'))
except sqlite3.OperationalError:
    pass
acts.sort()
starts = [a[0] for a in acts]

res = dict(db=db, iterations=[])
for s0, e0, it, g0 in iters:
    parts = [(s, e) for g, rs in byth.items() for s, e, t in rs if t == 'accDoExpectationOneParticle(total)' and s >= s0 and e <= e0]
    item = dict(iter=it, estep_s=(e0 - s0) / 1e9, particles=len(parts))
    if not parts:
        res['iterations'].append(item)
        continue
    a, b = min(p[0] for p in parts), max(p[1] for p in parts)
    item['loop_s'] = (b - a) / 1e9
    # fair-share union inside the loop span
    i0 = bisect.bisect_left(starts, a - 5_000_000_000)
    i1 = bisect.bisect_left(starts, b)
    ev = []
    for j in range(i0, i1):
        s, e = acts[j][0], acts[j][1]
        s, e = max(s, a), min(e, b)
        if e > s:
            ev.append((s, 1, j)); ev.append((e, -1, j))
    ev.sort(key=lambda x: (x[0], x[1]))
    active = set(); last = a; union = 0.0
    share = collections.Counter(); kshare = collections.Counter(); ksum = collections.Counter(); kcnt = collections.Counter()
    for t, d, j in ev:
        if active and t > last:
            dt = (t - last) / 1e9
            union += dt
            w = dt / len(active)
            for x in active:
                ac = acts[x]
                share[(ac[3], ac[4], ac[6])] += w
                kshare[ac[2]] += w
        last = t
        if d == 1:
            active.add(j)
        else:
            active.discard(j)
    copies = collections.Counter(); ncopy = collections.Counter()
    for j in range(i0, i1):
        ac = acts[j]
        if ac[0] < a or ac[0] > b:
            continue
        ksum[ac[2]] += (ac[1] - ac[0]) / 1e9; kcnt[ac[2]] += 1
        if ac[6] in ('H2D', 'D2H', 'D2D'):
            copies[(ac[3], ac[4], ac[6])] += ac[5]; ncopy[(ac[3], ac[4], ac[6])] += 1
    host = collections.Counter(); hcalls = collections.Counter()
    for g, rs in byth.items():
        for s, e, t in rs:
            if s >= a and e <= b:
                host[t.strip()] += (e - s) / 1e9; hcalls[t.strip()] += 1
    item.update(busy_union_s=union, busy_frac=union / max((b - a) / 1e9, 1e-9),
                gpu_share=[dict(body=k[0], stage=k[1], kind=k[2], s=v) for k, v in sorted(share.items(), key=lambda x: -x[1])],
                kernels=[dict(name=k, share_s=kshare[k], sum_s=ksum[k], n=kcnt[k]) for k in sorted(kshare, key=lambda x: -kshare[x])[:40]],
                copies=[dict(body=k[0], stage=k[1], kind=k[2], bytes=v, n=ncopy[k]) for k, v in sorted(copies.items(), key=lambda x: -x[1])],
                host_ranges=[dict(name=k, s=v, n=hcalls[k]) for k, v in sorted(host.items(), key=lambda x: -x[1])])
    res['iterations'].append(item)
res['api_calls'] = [dict(body=k[0], stage=k[1], api=k[2], n=v) for k, v in sorted(api_count.items(), key=lambda x: -x[1])[:200]]
with open(out, 'w') as f:
    json.dump(res, f, indent=1)
for it in res['iterations']:
    print('iter', it['iter'], 'estep %.1f s' % it['estep_s'], 'particles', it['particles'],
          'loop %.1f s busy %.1f s (%.0f%%)' % (it.get('loop_s', 0), it.get('busy_union_s', 0), 100 * it.get('busy_frac', 0)))
