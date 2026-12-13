#!/usr/bin/env python3
"""GPU context residency in an iteration window from an nsys --gpuctxsw=true sqlite (system scope: all contexts).
Events: 8 = RESTORE_START (context begins switching in), 7 = SAVE_END (context finished switching out).
A residency = RESTORE_START .. next SAVE_END of the same contextId (includes its own restore and save time).
Reports switch rate, residency-length distribution per process, and time with no context resident
(gap between one SAVE_END and the next RESTORE_START).  usage: ctxsw_an.py prof.sqlite IT_LO IT_HI"""
import collections, sqlite3, sys

db, lo_it, hi_it = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
c = sqlite3.connect(db)
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
its = {int(t.split()[1]): (s, e) for s, e, t in c.execute(f'select start, end, {txt} from NVTX_EVENTS where eventType = 59 and end is not null') if t and t.startswith('iter ')}
lo, hi = its[lo_it][0], its[hi_it][1]
ev = c.execute('select timestamp, tag, contextId, globalPid from GPU_CONTEXT_SWITCH_EVENTS where timestamp between ? and ? and tag in (7, 8) order by timestamp, seqNo', (lo, hi)).fetchall()
span = (hi - lo) / 1e9
pids = sorted({p for _, _, _, p in ev})
pname = {p: f'P{i}' for i, p in enumerate(pids)}
open_ = {}; res = collections.defaultdict(list); gaps = []; last_save = None; resident = 0
ctxs = collections.defaultdict(set)
for t, tag, ctx, pid in ev:
    ctxs[pname[pid]].add(ctx)
    if tag == 8:
        if resident == 0 and last_save is not None:
            gaps.append(t - last_save)
        open_[ctx] = (t, pid); resident += 1
    else:
        if ctx in open_:
            s, p = open_.pop(ctx); res[pname[p]].append(t - s); resident = max(resident - 1, 0)
        last_save = t
nsw = sum(1 for _, tag, _, _ in ev if tag == 8)
print(f'window it{lo_it}-{hi_it}: {span:.2f} s; {nsw} context switch-ins ({nsw/span:.0f}/s); contexts per process: '
      + ', '.join(f'{k}: {sorted(v)}' for k, v in sorted(ctxs.items())))
q = lambda xs, p: sorted(xs)[int(p * (len(xs) - 1))] / 1e3 if xs else 0
for p in sorted(res):
    r = res[p]
    print(f'{p}: {len(r)} residencies, total {sum(r)/1e9:.2f} s ({100*sum(r)/1e9/span:.0f}% of window); '
          f'length us p10 {q(r,.1):.0f} p50 {q(r,.5):.0f} p90 {q(r,.9):.0f} p99 {q(r,.99):.0f}')
print(f'no context resident: {len(gaps)} gaps, total {sum(gaps)/1e9:.2f} s ({100*sum(gaps)/1e9/span:.0f}%); '
      f'gap us p10 {q(gaps,.1):.0f} p50 {q(gaps,.5):.0f} p90 {q(gaps,.9):.0f} p99 {q(gaps,.99):.0f}')
# alternation: consecutive switch-ins from different processes vs the same process
seq = [pname[pid] for t, tag, ctx, pid in ev if tag == 8]
alt = sum(1 for a, b in zip(seq, seq[1:]) if a != b)
print(f'switch-ins followed by the other process: {alt} of {len(seq)-1} ({100*alt/max(len(seq)-1,1):.0f}%)')
# per-context residency totals
per = collections.Counter(); pern = collections.Counter(); open_ = {}
for t, tag, ctx, pid in ev:
    if tag == 8: open_[ctx] = t
    elif ctx in open_: per[(pname[pid], ctx)] += t - open_.pop(ctx); pern[(pname[pid], ctx)] += 1
for k, v in sorted(per.items()):
    print(f'  {k[0]} ctx {k[1]}: {pern[k]} residencies, {v/1e9:.2f} s, mean {v/1e3/max(pern[k],1):.0f} us')
