#!/usr/bin/env python3
"""Per-iteration GPU activity of both followers from per-rank nsys sqlite exports (FIX-BG-L3 auto-refine).

usage: local_kern.py GAP RUN_LOG prof_1.sqlite prof_2.sqlite

Iteration windows: clusters of back-projection kernel launches over both ranks (one launch per particle and
iteration in every iteration type), split at gaps > GAP s; window k is expectation iteration k of RUN_LOG.
Per window: span, busy union (kernel+memcpy+memset) per rank and over both ranks, kernel-only union over both
ranks, particles (= BP launches), kernel time per particle by class, launches per particle, fine-pass jobs per
particle (grid of diff2_fine_pre: one block per job, a job = one orientation x up to 7 consecutive translations),
D2H copies per particle. Phases: it1, it2, global it3+, local, final (last iteration).
nsys -t cuda slows the host side (~12-15% on BG), so busy fractions are slight underestimates.
"""
import collections
import re
import sqlite3
import sys

sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.logs import parse_refine_log  # noqa: E402

GAP = float(sys.argv[1])
LOG = sys.argv[2]
FILES = sys.argv[3:]
CLASSES = [('bp', r'backproject'), ('wavg', r'wavg'), ('fine', r'diff2_fine|diff2_CC_fine'),
           ('coarse', r'diff2_coarse|d2c|diff2_CC_coarse'),
           ('gemm(A2)', r'gemm|cutlass|xmma|ampere_|sm80_|sm89_|cublas|Kernel2|a2::'),
           ('fft', r'fft'), ('cub', r'cub::|radix'),
           ('weights', r'weight|exponent|significan|sigfinal|threshold|collect2'),
           ('prep', r'shift|translate|mask|norm|power|ctf|center|window')]


def cls(n):
    for k, p in CLASSES:
        if re.search(p, n):
            return k
    return 'other'


def union(iv, lo, hi):
    u = 0
    cs = ce = None
    for a, b in iv:
        a = max(a, lo)
        b = min(b, hi)
        if b <= a:
            continue
        if cs is None:
            cs, ce = a, b
        elif a > ce:
            u += ce - cs
            cs, ce = a, b
        else:
            ce = max(ce, b)
    if cs is not None:
        u += ce - cs
    return u


R = {}
for f in FILES:
    r = re.search(r'prof_(\d+)', f).group(1)
    c = sqlite3.connect(f)
    names = dict(c.execute('select id, value from StringIds'))
    cols = [x[1] for x in c.execute('pragma table_info(CUPTI_ACTIVITY_KIND_KERNEL)')]
    gx = 'gridX' if 'gridX' in cols else '0'
    K = [(s, e, names.get(n, '?'), g) for s, e, n, g in
         c.execute(f'select start, end, demangledName, {gx} from CUPTI_ACTIVITY_KIND_KERNEL') if 0 <= e - s < 5e9]
    M = [(s, e, b, k) for s, e, b, k in
         c.execute('select start, end, bytes, copyKind from CUPTI_ACTIVITY_KIND_MEMCPY') if 0 <= e - s < 5e9]
    try:
        S = [(s, e) for s, e in c.execute('select start, end from CUPTI_ACTIVITY_KIND_MEMSET') if 0 <= e - s < 5e9]
    except sqlite3.OperationalError:
        S = []
    K.sort()
    R[r] = dict(K=K, M=sorted(M), iv=sorted([(s, e) for s, e, _, _ in K] + [(s, e) for s, e, _, _ in M] + S),
                kiv=[(s, e) for s, e, _, _ in K])
ranks = sorted(R)
allv = sorted(x for r in ranks for x in R[r]['iv'])
allk = sorted(x for r in ranks for x in R[r]['kiv'])

bp = sorted((s, e) for r in ranks for s, e, n, _ in R[r]['K'] if 'backproject' in n)
wins = []
lo, hi = bp[0]
for s, e in bp[1:]:
    if s - hi > GAP * 1e9:
        wins.append((lo, hi))
        lo, hi = s, e
    else:
        hi = max(hi, e)
wins.append((lo, hi))

log = parse_refine_log(LOG)
its = log['iterations']
print(f'ranks {ranks}; iteration windows {len(wins)}; log expectation iterations {len(its)}; wall {log["wall_seconds"]}')
if len(wins) != len(its):
    print('WARNING: window count != iteration count; phase labels may be wrong')


def phase(k):
    it = its[k] if k < len(its) else {}
    n = k + 1
    if n == len(its):
        return 'final'
    if n == 1:
        return 'it1'
    if n == 2:
        return 'it2'
    return 'local' if it.get('local_searches') else 'global'


rows = []
for k, (lo, hi) in enumerate(wins):
    row = dict(it=k + 1, phase=phase(k), span=(hi - lo) / 1e9,
               busy_all=union(allv, lo, hi) / 1e9, kern_all=union(allk, lo, hi) / 1e9)
    cs = collections.Counter()
    nk = collections.Counter()
    parts = 0
    launches = 0
    fine_jobs = []
    d2h = 0
    for r in ranks:
        row[f'busy_r{r}'] = union(R[r]['iv'], lo, hi) / 1e9
        for s, e, n, g in R[r]['K']:
            if s < lo or s > hi:
                continue
            launches += 1
            cs[cls(n)] += (e - s) / 1e9
            nk[n[:70]] += (e - s) / 1e9
            if 'backproject' in n:
                parts += 1
            if 'diff2_fine' in n:
                fine_jobs.append(g)
        for s, e, b, kind in R[r]['M']:
            if lo <= s <= hi and kind == 2:
                d2h += 1
    row.update(parts=parts, cls=cs, names=nk, launches=launches, fine_jobs=fine_jobs, d2h=d2h)
    rows.append(row)

print('\n## Per iteration (both followers)')
print('it phase   span_s busy_all kern_all ' + ' '.join(f'busy_r{r}' for r in ranks) +
      '  parts  kern_us/part  fine_jobs/part(med) launches/part d2h/part')
for w in rows:
    ksum = sum(w['cls'].values())
    fj = sorted(w['fine_jobs'])
    med = fj[len(fj) // 2] if fj else 0
    print(f"{w['it']:2d} {w['phase']:7s} {w['span']:6.2f} {w['busy_all']:6.2f} ({w['busy_all']/w['span']*100:3.0f}%) "
          f"{w['kern_all']:6.2f} ({w['kern_all']/w['span']*100:3.0f}%) " +
          ' '.join(f"{w[f'busy_r{r}']:6.2f}" for r in ranks) +
          f"  {w['parts']:5d}  {ksum/max(w['parts'],1)*1e6:8.0f}  {med:6d}  {w['launches']/max(w['parts'],1):6.1f}"
          f"  {w['d2h']/max(w['parts'],1):5.1f}")

print('\n## Per phase')
ph = collections.OrderedDict()
for w in rows:
    p = ph.setdefault(w['phase'], dict(span=0, busy_all=0, kern_all=0, parts=0, cls=collections.Counter(),
                                       names=collections.Counter(), launches=0, fine_jobs=[], d2h=0, n=0))
    for key in ('span', 'busy_all', 'kern_all', 'parts', 'launches', 'd2h'):
        p[key] += w[key]
    p['cls'].update(w['cls'])
    p['names'].update(w['names'])
    p['fine_jobs'] += w['fine_jobs']
    p['n'] += 1
classes = [k for k, _ in CLASSES] + ['other']
print('phase   iters span_s busy_all kern_all parts | kernel us per particle: ' + ' '.join(classes) + ' | total')
for name, p in ph.items():
    pp = max(p['parts'], 1)
    print(f"{name:7s} {p['n']:3d} {p['span']:7.2f} {p['busy_all']:6.2f} ({p['busy_all']/p['span']*100:3.0f}%) "
          f"{p['kern_all']:6.2f} ({p['kern_all']/p['span']*100:3.0f}%) {p['parts']:6d} | " +
          ' '.join(f"{p['cls'][k]/pp*1e6:5.0f}" for k in classes) + f" | {sum(p['cls'].values())/pp*1e6:6.0f}")
for name in ('local', 'global', 'it2'):
    if name not in ph:
        continue
    p = ph[name]
    pp = max(p['parts'], 1)
    fj = sorted(p['fine_jobs'])
    q = lambda f: fj[min(int(f * len(fj)), len(fj) - 1)] if fj else 0
    print(f"\n## {name}: fine-pass jobs per particle p10/p50/p90 = {q(0.1)}/{q(0.5)}/{q(0.9)}; "
          f"launches/particle {p['launches']/pp:.1f}; D2H copies/particle {p['d2h']/pp:.1f}")
    tot = sum(p['names'].values())
    for n, t in p['names'].most_common(12):
        print(f"  {t/tot*100:5.1f}%  {t/pp*1e6:7.1f} us/particle  {n}")
