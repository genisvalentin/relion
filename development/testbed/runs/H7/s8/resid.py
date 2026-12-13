#!/usr/bin/env python3
# GPU context residency in a window of iterations, from an nsys sqlite with GPU context-switch tracing.
# Usage: resid.py <sqlite> <first iter> <last iter>
# Prints, per (globalPid, contextId): residencies and total resident time, then a histogram of how many contexts
# are resident at once and the "nothing resident" gaps.
import sqlite3, sys, collections

db, i0, i1 = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
c = sqlite3.connect(db)
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
its = {}
for s, e, t in c.execute(f'select start, end, {txt} from NVTX_EVENTS where eventType = 59 and end is not null'):
    if t and t.startswith('iter '):
        try:
            its[int(t.split()[1])] = (s, e)
        except ValueError:
            pass
lo, hi = its[i0][0], its[i1][1]
print(f'window it{i0}-{i1}: {(hi - lo) / 1e9:.2f} s')
tags = collections.Counter(r[0] for r in c.execute(
    'select tag from GPU_CONTEXT_SWITCH_EVENTS where timestamp between ? and ?', (lo, hi)))
print('tags in window:', dict(tags))
ev = c.execute('select timestamp, tag, contextId, globalPid from GPU_CONTEXT_SWITCH_EVENTS '
               'where timestamp between ? and ? order by timestamp, seqNo', (lo, hi)).fetchall()
# tag 8 = switch in (start), tag 7 = switch out (end) -- as used by ctxsw_an.py; report other tags raw
openc = {}
res = collections.defaultdict(lambda: [0, 0])
hist = collections.Counter()
last = ev[0][0] if ev else lo
for t, tag, ctx, pid in ev:
    hist[len(openc)] += t - last
    last = t
    key = (pid >> 24, ctx)
    if tag == 8:
        openc[key] = t
    elif tag == 7:
        if key in openc:
            r = res[key]
            r[0] += 1
            r[1] += t - openc.pop(key)
tot = sum(hist.values())
print('resident-context count histogram (% of covered time):',
      {k: round(100 * v / max(1, tot), 1) for k, v in sorted(hist.items())})
by_pid = collections.defaultdict(lambda: [0, 0, 0])
for (pid, ctx), (n, t) in res.items():
    b = by_pid[pid]
    b[0] += 1
    b[1] += n
    b[2] += t
for pid, (nctx, n, t) in sorted(by_pid.items(), key=lambda x: -x[1][2]):
    print(f'pid {pid}: {nctx} contexts, {n} residencies, {t / 1e9:.2f} s resident ({100 * t / (hi - lo):.1f}% of window)')
# process names if available
try:
    names = dict(c.execute('select globalPid >> 24, name from PROCESSES'))
    for pid in by_pid:
        print(' ', pid, names.get(pid))
except Exception as e:
    print('no PROCESSES table', e)
