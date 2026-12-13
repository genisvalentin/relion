#!/usr/bin/env python3
"""Host-time split of named NVTX stage ranges into CUDA runtime API time (by API) and the remainder (CPU).

usage: stage_api_split.py RANK.sqlite STAGE [STAGE ...]
For every thread, sums the duration of runtime API calls that start inside each instance of the named NVTX range
(innermost-agnostic: any call inside the range counts), and reports per stage: range total, API total by name,
remainder. Durations are host wall summed over threads and instances (nested worker totals, not wall).
"""
import bisect, collections, sqlite3, sys

db, stages = sys.argv[1], set(sys.argv[2:])
c = sqlite3.connect(db)
S = dict(c.execute('select id, value from StringIds'))
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
ranges = collections.defaultdict(list)   # tid -> [(start, end, name)]
for s, e, t, g in c.execute(f'select start, end, {txt}, globalTid from NVTX_EVENTS where end is not null and end >= start'):
    if t in stages:
        ranges[g].append((s, e, t))
for g in ranges:
    ranges[g].sort()
starts = {g: [r[0] for r in v] for g, v in ranges.items()}
tot = collections.Counter()
api = collections.defaultdict(collections.Counter)
cnt = collections.defaultdict(collections.Counter)
for g, v in ranges.items():
    for s, e, t in v:
        tot[t] += e - s
for s, e, nid, g in c.execute('select start, end, nameId, globalTid from CUPTI_ACTIVITY_KIND_RUNTIME'):
    if g not in ranges or e < s:
        continue
    i = bisect.bisect_right(starts[g], s) - 1
    # walk back over overlapping candidates (ranges of different stages do not nest here)
    while i >= 0:
        rs, re_, t = ranges[g][i]
        if rs <= s <= re_:
            api[t][S.get(nid, str(nid))] += e - s
            cnt[t][S.get(nid, str(nid))] += 1
            break
        if re_ < s and i < len(ranges[g]) - 1:
            break
        i -= 1
for t in sorted(tot, key=lambda k: -tot[k]):
    a = sum(api[t].values())
    print(f'{t}: range {tot[t]*1e-9:.2f} s, CUDA API {a*1e-9:.2f} s, remainder {(tot[t]-a)*1e-9:.2f} s')
    for name, d in api[t].most_common(6):
        print(f'    {name:40s} {d*1e-9:8.3f} s  n={cnt[t][name]}')
