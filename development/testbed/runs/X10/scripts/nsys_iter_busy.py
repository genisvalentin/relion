#!/usr/bin/env python3
"""Per-iteration GPU busy from per-rank nsys sqlite exports of an MPI auto-refine.
Segments each follower's GPU timeline into bursts separated by idle gaps > GAP s (E-step particle loops are
dense bursts; M-step/setup are GPU-idle gaps). Reports, per burst: span, busy union (kernel+memcpy+memset) per
follower, union across followers (whole-GPU busy), kernel sums by class. Absolute times via session start."""
import sqlite3, sys, collections, re
GAP = float(sys.argv[1]); files = sys.argv[2:]
def classify(n):
    n = n.lower()
    for k, pat in [('bp', 'backproject'), ('wavg', 'wavg'), ('fine', 'diff2_fine'), ('coarse', 'diff2_coarse'),
                   ('gemm', 'gemm|sgemm|cutlass|xmma|ampere|sm80|sm89|cublas'), ('cc', 'diff2_cc|_cc_'),
                   ('fft', 'fft|regular_fft|vector_fft'), ('sort', 'radix|sort|scan|reduce|select|cub'),
                   ('weights', 'weight|exponent|significan|sigfinal|threshold'), ('prep', 'shift|translate|mask|norm|power|ctf|centerfft|window')]:
        if re.search(pat, n): return k
    return 'other'
ranks = {}
for f in files:
    c = sqlite3.connect(f)
    t0 = c.execute("select value from TARGET_INFO_SESSION_START_TIME").fetchone() if False else None
    names = dict(c.execute('select id,value from StringIds').fetchall())
    iv = []; kern = []
    for (s, e, nm) in c.execute('select start,end,demangledName from CUPTI_ACTIVITY_KIND_KERNEL'):
        iv.append((s, e)); kern.append((s, e, classify(names.get(nm, ''))))
    for t in ('CUPTI_ACTIVITY_KIND_MEMCPY', 'CUPTI_ACTIVITY_KIND_MEMSET'):
        try: iv += c.execute(f'select start,end from {t}').fetchall()
        except Exception: pass
    if not iv: continue
    iv.sort(); kern.sort()
    r = re.search(r'prof_(\d+)', f).group(1)
    ranks[r] = (iv, kern)
def union(iv, lo=None, hi=None):
    u = 0; cs = ce = None
    for a, b in iv:
        if lo is not None: a = max(a, lo); b = min(b, hi)
        if b <= a: continue
        if cs is None: cs, ce = a, b
        elif a > ce: u += ce - cs; cs, ce = a, b
        else: ce = max(ce, b)
    if cs is not None: u += ce - cs
    return u
# bursts from the union of all ranks' activity (common clock: nsys timestamps are host-synchronised ns)
allv = sorted(x for r in ranks.values() for x in r[0])
bursts = []; s, e = allv[0]
for a, b in allv[1:]:
    if a - e > GAP * 1e9: bursts.append((s, e)); s, e = a, b
    else: e = max(e, b)
bursts.append((s, e))
print(f"ranks {sorted(ranks)}; bursts (gap>{GAP}s): {len(bursts)}")
hdr = "burst start_s span_s " + " ".join(f"busy_r{r}" for r in sorted(ranks)) + " busy_all  " + "  ".join(f"r{r}:{k}" for r in sorted(ranks) for k in ('bp','fine','wavg','coarse','gemm','cc','fft','sort','weights','prep','other'))
print(hdr)
T0 = bursts[0][0]; tot = collections.Counter()
for i, (lo, hi) in enumerate(bursts):
    span = (hi - lo) / 1e9
    if span < 0.2: continue
    row = [f"{i:3d}", f"{(lo-T0)/1e9:8.1f}", f"{span:7.2f}"]
    for r in sorted(ranks): row.append(f"{union(ranks[r][0], lo, hi)/1e9:6.2f}")
    row.append(f"{union(allv, lo, hi)/1e9:6.2f}")
    for r in sorted(ranks):
        cs = collections.Counter()
        for a, b, k in ranks[r][1]:
            if a >= lo and b <= hi: cs[k] += (b - a) / 1e9
        for k in ('bp','fine','wavg','coarse','gemm','cc','fft','sort','weights','prep','other'):
            row.append(f"{cs[k]:5.2f}"); tot[(r, k)] += cs[k]
    print(" ".join(row))
print("kernel totals:", {f"r{r}:{k}": round(v, 2) for (r, k), v in sorted(tot.items()) if v > 0.05})
