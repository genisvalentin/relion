#!/usr/bin/env python3
"""H7-S7 host CPU profile of one follower (nsys sqlite with process-tree sampling, DWARF backtraces, context switches,
NVTX stage ranges from RELION_NVTX_STAGES=1).

usage: cpu_samples.py RANK.sqlite IT_LO IT_HI [TOP]

Window = union of `iter NNN` NVTX ranges (follower main thread) for IT_LO..IT_HI. Worker threads = threads with
`accDoExpectationOneParticle` ranges in the window. Each CPU sample on a worker thread is attributed to the innermost
enclosing NVTX stage range on that thread. Reports: per-stage samples (self, i.e. innermost) and ms per particle,
on-CPU vs off-CPU time of the workers (SCHED_EVENTS), modules, leaf functions, inclusive functions, and per-stage
top leaves. Sample counts convert to CPU time with the per-thread on-CPU time measured from the context switches.
"""
import sqlite3, collections, sys, bisect

db, it_lo, it_hi = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
TOP = int(sys.argv[4]) if len(sys.argv) > 4 else 30
c = sqlite3.connect(db)
S = dict(c.execute('select id, value from StringIds'))
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
rows = c.execute(f'select start, end, {txt}, globalTid from NVTX_EVENTS where eventType = 59 and end is not null').fetchall()
iters = sorted((s, e, int(t.split()[1])) for s, e, t, g in rows if t and t.startswith('iter '))
wins = [(s, e) for s, e, i in iters if it_lo <= i <= it_hi]
if not wins:
    sys.exit('no iteration ranges in window')
wins.sort()
wstarts = [w[0] for w in wins]
def in_win(t):
    i = bisect.bisect_right(wstarts, t) - 1
    return i >= 0 and t <= wins[i][1]
win_len = sum(e - s for s, e in wins)

stage = collections.defaultdict(list)
for s, e, t, g in rows:
    if t and not t.startswith('iter ') and in_win(s):
        stage[g].append((s, e, t))
workers = {g for g, rs in stage.items() if any(t.startswith('accDoExpectationOneParticle') for _, _, t in rs)}
nparts = sum(1 for g in workers for s, e, t in stage[g] if t.startswith('accDoExpectationOneParticle'))
print(f'iterations {it_lo}-{it_hi}: window {win_len/1e9:.2f} s, {len(workers)} worker threads, {nparts} particle-iterations')

# innermost-stage lookup per thread: flatten nested ranges into elementary segments
seg = {}
for g in workers:
    rs = sorted(stage[g], key=lambda r: (r[0], -r[1]))
    pts = sorted({x for s, e, _ in rs for x in (s, e)})
    # assign each elementary interval [pts[k], pts[k+1]) the innermost (latest-starting, still open) range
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

# on-CPU time per worker inside the window from context switches
oncpu = collections.Counter()
last_in = {}
for s, cpu, isin, g, st, tb in c.execute('select start, cpu, isSchedIn, globalTid, threadState, threadBlock from SCHED_EVENTS order by start'):
    if g not in workers:
        continue
    if isin:
        last_in[g] = s
    elif g in last_in:
        a, b = last_in.pop(g), s
        # clip to windows
        i = bisect.bisect_right(wstarts, a) - 1
        for (ws, we) in wins[max(i, 0):]:
            if ws > b:
                break
            lo_, hi_ = max(a, ws), min(b, we)
            if hi_ > lo_:
                oncpu[g] += hi_ - lo_
tot_on = sum(oncpu.values())
print(f'worker on-CPU {tot_on/1e9:.2f} thread-s of {len(workers)*win_len/1e9:.2f} thread-s in window '
      f'({100*tot_on/max(1,len(workers)*win_len):.0f}%); {tot_on/1e6/max(nparts,1):.3f} ms on-CPU per particle-iteration')

# callchains
chains = collections.defaultdict(list)
for cid, sym, mod, km, depth in c.execute('select id, symbol, module, kernelMode, stackDepth from SAMPLING_CALLCHAINS'):
    chains[cid].append((depth, S.get(sym, '?'), S.get(mod, '?'), km))
for v in chains.values():
    v.sort()
def short_mod(m):
    return m.rsplit('/', 1)[-1] if m else '?'

nsamp = collections.Counter(); per_stage = collections.Counter(); leaf = collections.Counter(); mods = collections.Counter()
incl = collections.Counter(); stage_leaf = collections.defaultdict(collections.Counter); kern = 0; total = 0
stage_mod = collections.defaultdict(collections.Counter)
for sid, t, g in c.execute('select id, start, globalTid from COMPOSITE_EVENTS'):
    if g not in workers or not in_win(t):
        continue
    ch = chains.get(sid)
    if not ch:
        continue
    total += 1; nsamp[g] += 1
    st = stage_at(g, t)
    per_stage[st] += 1
    d0, sym, mod, km = ch[0]
    m = short_mod(mod)
    key = f'{sym}  [{m}]'
    leaf[key] += 1; mods[m] += 1; stage_leaf[st][key] += 1; stage_mod[st][m] += 1
    if km:
        kern += 1
    seen = set()
    for d, s2, m2, k2 in ch:
        k = f'{s2}  [{short_mod(m2)}]'
        if k not in seen:
            seen.add(k); incl[k] += 1
ms_per_sample = tot_on / 1e6 / max(total, 1)
print(f'{total} worker samples in window ({ms_per_sample*1e3:.1f} us on-CPU per sample); kernel-mode leaf {100*kern/max(total,1):.1f}%')
def ms(n):
    return n * ms_per_sample / max(nparts, 1)
print('\n== on-CPU per innermost stage (ms per particle-iteration, share)')
for st, n in per_stage.most_common():
    print(f'{ms(n):8.3f} ms {100*n/total:5.1f}%  {st}')
print('\n== modules (self)')
for m, n in mods.most_common(15):
    print(f'{ms(n):8.3f} ms {100*n/total:5.1f}%  {m}')
print(f'\n== top {TOP} leaf functions (self)')
for k, n in leaf.most_common(TOP):
    print(f'{ms(n):8.3f} ms {100*n/total:5.1f}%  {k[:150]}')
print(f'\n== top {TOP} inclusive functions')
for k, n in incl.most_common(TOP + 20):
    print(f'{ms(n):8.3f} ms {100*n/total:5.1f}%  {k[:150]}')
print('\n== per stage: modules and top leaves')
for st, n in per_stage.most_common(12):
    print(f'-- {st}: {ms(n):.3f} ms; modules: ' + ', '.join(f'{m} {100*x/n:.0f}%' for m, x in stage_mod[st].most_common(4)))
    for k, x in stage_leaf[st].most_common(8):
        print(f'     {ms(x):7.3f} ms {100*x/n:5.1f}%  {k[:140]}')
