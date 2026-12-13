#!/usr/bin/env python3
"""H7-S8 sizing: GPU work items per particle in the local iterations of one follower (nsys -t cuda sqlite).
Windows = clusters of back-projection launches split at gaps > GAP s (as local_kern.py); local = windows LO..HI (1-based).
Reports per particle: kernels by name (count, us, median grid blocks), memcpy by kind/size, memsets; and the
distribution of per-kernel durations.  usage: work_items.py prof_R.sqlite [LO HI GAP]"""
import collections, sqlite3, statistics, sys

db = sys.argv[1]
LO, HI = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 3 else (11, 20)
GAP = float(sys.argv[4]) if len(sys.argv) > 4 else 0.15
c = sqlite3.connect(db)
names = dict(c.execute('select id, value from StringIds'))
K = c.execute('select start, end, shortName, gridX*gridY*gridZ, blockX*blockY*blockZ from CUPTI_ACTIVITY_KIND_KERNEL order by start').fetchall()
bp = [s for s, e, n, g, b in K if 'backproject' in names[n]]
wins = []; ws = bp[0]; prev = bp[0]
for s in bp[1:]:
    if s - prev > GAP * 1e9:
        wins.append((ws, prev)); ws = s
    prev = s
wins.append((ws, prev))
lo, hi = wins[LO - 1][0], wins[HI - 1][1]
nparts = sum(1 for s in bp if lo <= s <= hi)
print(f'{len(wins)} windows; local {LO}-{HI}: {(hi-lo)/1e9:.2f} s, {nparts} particles (BP launches)')
kc = collections.Counter(); kt = collections.Counter(); kg = collections.defaultdict(list); durs = []
for s, e, n, g, b in K:
    if lo <= s <= hi:
        nm = names[n][:60]
        kc[nm] += 1; kt[nm] += e - s; kg[nm].append(g); durs.append(e - s)
M = c.execute('select start, end, copyKind, bytes from CUPTI_ACTIVITY_KIND_MEMCPY').fetchall()
kind = {1: 'H2D', 2: 'D2H', 8: 'D2D', 10: 'P2P'}
mc = collections.Counter(); mt = collections.Counter()
for s, e, k, by in M:
    if lo <= s <= hi:
        sz = '<4K' if by < 4096 else ('<64K' if by < 65536 else ('<1M' if by < 1 << 20 else '>=1M'))
        key = f'{kind.get(k, k)} {sz}'
        mc[key] += 1; mt[key] += e - s
try:
    ms = c.execute('select count(*), sum(end-start) from CUPTI_ACTIVITY_KIND_MEMSET where start between ? and ?', (lo, hi)).fetchone()
except sqlite3.OperationalError:
    ms = (0, 0)
nk = sum(kc.values()); nm_ = sum(mc.values())
print(f'per particle: {nk/nparts:.1f} kernels ({sum(kt.values())/1e3/nparts:.0f} us), {nm_/nparts:.1f} memcpys '
      f'({sum(mt.values())/1e3/nparts:.0f} us), {ms[0]/nparts:.1f} memsets ({(ms[1] or 0)/1e3/nparts:.0f} us)')
durs.sort(); q = lambda p: durs[int(p * (len(durs) - 1))] / 1e3
print(f'kernel durations us: p10 {q(.1):.1f} p50 {q(.5):.1f} p90 {q(.9):.1f} p99 {q(.99):.1f}; '
      f'share of kernels < 5 us {100*sum(1 for d in durs if d < 5000)/len(durs):.0f}%, < 10 us {100*sum(1 for d in durs if d < 10000)/len(durs):.0f}%')
print('== kernels per particle (count, us per particle, mean us per launch, median grid blocks)')
for nm, n in kc.most_common(40):
    print(f'{n/nparts:6.2f}  {kt[nm]/1e3/nparts:7.1f} us  {kt[nm]/1e3/n:7.1f} us/launch  grid {statistics.median(kg[nm]):7.0f}  {nm}')
print('== memcpy per particle (count, us per particle)')
for k, n in sorted(mc.items(), key=lambda x: -x[1]):
    print(f'{n/nparts:6.2f}  {mt[k]/1e3/nparts:7.1f} us  {k}')
