#!/usr/bin/env python3
"""H7-S7: where do worker threads sleep? Off-CPU time of one follower's workers in an iteration window, attributed to
the innermost NVTX stage at switch-out ("(no stage)" = between particles: job tail, next-job wait, OpenMP barrier).

usage: offcpu.py RANK.sqlite IT_LO IT_HI
Also reports the per-thread fraction of the window spent inside accDoExpectationOneParticle ranges (busy-with-a-
particle), and the gaps between consecutive particle ranges on a thread (count, total, p50/p90/max).
"""
import sqlite3, collections, sys, bisect

db, it_lo, it_hi = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
c = sqlite3.connect(db)
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
rows = c.execute(f'select start, end, {txt}, globalTid from NVTX_EVENTS where eventType = 59 and end is not null').fetchall()
wins = sorted((s, e) for s, e, t, g in rows if t and t.startswith('iter ') and it_lo <= int(t.split()[1]) <= it_hi)
wst = [w[0] for w in wins]
def in_win(t):
    i = bisect.bisect_right(wst, t) - 1
    return i >= 0 and t <= wins[i][1]
win_len = sum(e - s for s, e in wins)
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
    return out[i][2] or '(no stage)'
off = collections.Counter(); offn = collections.Counter(); on = 0
last_in, last_out = {}, {}
def clip(a, b):
    tot = 0
    i = bisect.bisect_right(wst, a) - 1
    for ws, we in wins[max(i, 0):]:
        if ws > b:
            break
        lo, hi = max(a, ws), min(b, we)
        if hi > lo:
            tot += hi - lo
    return tot
for s, isin, g in c.execute('select start, isSchedIn, globalTid from SCHED_EVENTS order by start'):
    if g not in workers:
        continue
    if isin:
        if g in last_out:
            a = last_out.pop(g)
            d = clip(a, s)
            if d > 0:
                st = stage_at(g, a)
                off[st] += d; offn[st] += 1
        last_in[g] = s
    else:
        if g in last_in:
            on += clip(last_in.pop(g), s)
        last_out[g] = s
tot_off = sum(off.values())
W = len(workers) * win_len
print(f'iterations {it_lo}-{it_hi}: {len(workers)} workers, window {win_len/1e9:.2f} s, {nparts} particle-iterations')
print(f'on-CPU {on/1e9:.2f} thread-s ({100*on/W:.0f}%), off-CPU {tot_off/1e9:.2f} thread-s ({100*tot_off/W:.0f}%); '
      f'per particle-iteration: on {on/1e6/nparts:.3f} ms, off {tot_off/1e6/nparts:.3f} ms')
print('== off-CPU by stage at switch-out (ms per particle-iteration, share of off-CPU, switches per particle, mean us)')
for st, d in off.most_common(18):
    print(f'{d/1e6/nparts:8.3f} ms {100*d/tot_off:5.1f}%  {offn[st]/nparts:6.2f}/p  {d/1e3/max(offn[st],1):8.1f} us  {st}')
# particle-range occupancy and gaps
busy = 0; gaps = []
for g in workers:
    ps = sorted((s, e) for s, e, t in stage[g] if t.startswith('accDoExpectationOneParticle'))
    busy += sum(e - s for s, e in ps)
    for (s0, e0), (s1, e1) in zip(ps, ps[1:]):
        if in_win(e0) and in_win(s1):
            gaps.append(s1 - e0)
gaps.sort()
q = lambda p: gaps[min(len(gaps) - 1, int(p * len(gaps)))] / 1e3 if gaps else 0
print(f'inside particle ranges: {100*busy/W:.1f}% of worker time; gaps between particles on a thread: n={len(gaps)}, '
      f'total {sum(gaps)/1e9:.2f} thread-s ({100*sum(gaps)/W:.1f}%), p50 {q(.5):.1f} us, p90 {q(.9):.1f} us, p99 {q(.99):.1f} us, max {q(1.0):.0f} us')
big = [x for x in gaps if x > 2e6]
print(f'gaps > 2 ms: n={len(big)} ({len(big)/max(nparts,1):.3f} per particle), total {sum(big)/1e9:.2f} thread-s ({100*sum(big)/W:.1f}% of worker time)')
