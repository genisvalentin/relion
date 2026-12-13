#!/usr/bin/env python3
"""H7-S7: caller attribution for selected leaf frames in a follower's CPU samples (local iterations).

usage: callers.py RANK.sqlite IT_LO IT_HI LEAF_SUBSTR [LEAF_SUBSTR ...]

For worker-thread samples in the iteration window whose leaf frame (symbol or 0x address, plus module) contains any
LEAF_SUBSTR, prints the most common chains of the first 4 symbolised relion_refine_mpi frames above the leaf, with
ms per particle-iteration (same conversion as cpu_samples.py: on-CPU time from context switches / samples).
"""
import sqlite3, collections, sys, bisect

db, it_lo, it_hi = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
pats = sys.argv[4:]
c = sqlite3.connect(db)
S = dict(c.execute('select id, value from StringIds'))
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
rows = c.execute(f'select start, end, {txt}, globalTid from NVTX_EVENTS where eventType = 59 and end is not null').fetchall()
wins = sorted((s, e) for s, e, t, g in rows if t and t.startswith('iter ') and it_lo <= int(t.split()[1]) <= it_hi)
wst = [w[0] for w in wins]
def in_win(t):
    i = bisect.bisect_right(wst, t) - 1
    return i >= 0 and t <= wins[i][1]
workers = {g for s, e, t, g in rows if t and t.startswith('accDoExpectationOneParticle') and in_win(s)}
nparts = sum(1 for s, e, t, g in rows if t and t.startswith('accDoExpectationOneParticle') and in_win(s) and g in workers)
oncpu = 0; last = {}
for s, isin, g in c.execute('select start, isSchedIn, globalTid from SCHED_EVENTS order by start'):
    if g not in workers:
        continue
    if isin:
        last[g] = s
    elif g in last:
        a, b = last.pop(g), s
        i = bisect.bisect_right(wst, a) - 1
        for ws, we in wins[max(i, 0):]:
            if ws > b:
                break
            lo, hi = max(a, ws), min(b, we)
            if hi > lo:
                oncpu += hi - lo
chains = collections.defaultdict(list)
for cid, sym, mod, depth in c.execute('select id, symbol, module, stackDepth from SAMPLING_CALLCHAINS'):
    chains[cid].append((depth, S.get(sym, '?'), (S.get(mod, '?') or '?').rsplit('/', 1)[-1]))
for v in chains.values():
    v.sort()
total = 0; hits = collections.Counter(); leafs = collections.Counter()
for sid, t, g in c.execute('select id, start, globalTid from COMPOSITE_EVENTS'):
    if g not in workers or not in_win(t):
        continue
    ch = chains.get(sid)
    if not ch:
        continue
    total += 1
    leaf = f'{ch[0][1]} [{ch[0][2]}]'
    if not any(p in leaf for p in pats):
        continue
    rel = [f[1].split('(')[0][-60:] for f in ch[1:] if f[2] == 'relion_refine_mpi'][:4]
    hits[(leaf[:70], ' <- '.join(rel))] += 1; leafs[leaf[:70]] += 1
msps = oncpu / 1e6 / max(total, 1) / max(nparts, 1)
print(f'{total} worker samples, {nparts} particle-iterations, {msps*1e3:.3f} us per sample per particle')
for l, n in leafs.most_common():
    print(f'LEAF {n*msps:7.3f} ms  {l}')
for (l, chain), n in hits.most_common(40):
    print(f'{n*msps:7.3f} ms  {l[:45]:45s} <- {chain}')
