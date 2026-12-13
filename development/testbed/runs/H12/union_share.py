#!/usr/bin/env python3
# H12: fair-share attribution of follower rank 1's GPU-busy timeline to kernels and copies inside its particle loops
# for iterations IT_LO..IT_HI (FIX-BG-L3 local iterations: one follower on the GPU at a time under H10 turns).
# Every instant of the kernel+copy union is split equally among the activities running at that instant, so the
# per-name shares add up to the union. A kernel that mostly runs alone gets most of its duration; a kernel that
# always overlaps others gets a fraction. usage: union_share.py prof_r1.sqlite IT_LO IT_HI [TOP]
# COPYSIZES=N also lists the N most frequent exact memcpy sizes per kind (copies/particle, KB, duration us/particle).
import sqlite3, sys, os, collections

db, lo, hi = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
top = int(sys.argv[4]) if len(sys.argv) > 4 else 30
if not os.path.exists(db):
    sys.exit("missing " + db)
c = sqlite3.connect(db)
strs = dict(c.execute("select id, value from StringIds"))
iters, parts = {}, []
for s, e, t, tid in c.execute("select start, end, text, textId from NVTX_EVENTS where end is not null and end > start"):
    n = t if t is not None else strs.get(tid, "")
    if n.startswith("iter "):
        try:
            iters[int(n.split()[1])] = (s, e)
        except ValueError:
            pass
    elif n == "accDoExpectationOneParticle(total)":
        parts.append((s, e))
spans, npart = [], 0
for it in range(lo, hi + 1):
    if it not in iters:
        continue
    a, b = iters[it]
    ps = [p for p in parts if p[0] >= a and p[1] <= b]
    if ps:
        spans.append((min(p[0] for p in ps), max(p[1] for p in ps)))
        npart += len(ps)
if not spans:
    sys.exit("no particle spans")
loop = sum(b - a for a, b in spans) / 1e9

acts = []   # (start, end, name, bytes)
for s, e, nid in c.execute("select start, end, shortName from CUPTI_ACTIVITY_KIND_KERNEL where end >= start and end - start < 5000000000"):
    acts.append((s, e, strs.get(nid, str(nid)), 0))
kinds = {1: "H2D", 2: "D2H", 8: "D2D", 10: "P2P"}
for s, e, k, b in c.execute("select start, end, copyKind, bytes from CUPTI_ACTIVITY_KIND_MEMCPY where end >= start and end - start < 5000000000"):
    acts.append((s, e, "[memcpy %s]" % kinds.get(k, str(k)), b))
try:
    for s, e in c.execute("select start, end from CUPTI_ACTIVITY_KIND_MEMSET where end >= start and end - start < 5000000000"):
        acts.append((s, e, "[memset]", 0))
except sqlite3.OperationalError:
    pass
csz = collections.Counter(); cszdur = collections.Counter()

import bisect
acts.sort()
starts = [x[0] for x in acts]
share = collections.Counter(); dur = collections.Counter(); cnt = collections.Counter()
union = 0.0
for a, b in spans:
    ev = []
    i0 = bisect.bisect_left(starts, a - 200000000)   # no activity here is longer than 0.2 s
    i1 = bisect.bisect_left(starts, b)
    for s, e, n, nb in acts[i0:i1]:
        if e <= a or s >= b:
            continue
        s2, e2 = max(s, a), min(e, b)
        dur[n] += (e2 - s2); cnt[n] += 1
        if nb:
            csz[(n, nb)] += 1; cszdur[(n, nb)] += (e2 - s2)
        ev.append((s2, 1, n)); ev.append((e2, -1, n))
    ev.sort(key=lambda x: (x[0], x[1]))
    running = collections.Counter(); nrun = 0; t0 = a
    for t, d, n in ev:
        if nrun > 0 and t > t0:
            dt = t - t0
            union += dt
            for k, m in running.items():
                if m:
                    share[k] += dt * m / nrun
        t0 = t
        running[n] += d; nrun += d
union /= 1e9
print(f"iters {lo}-{hi}: {npart} particles, loop {loop:.3f} s, kernel+copy union {union:.3f} s ({100*union/loop:.1f}% of loop), "
      f"union per particle {1e6*union/npart:.1f} us, loop per particle {1e6*loop/npart:.1f} us")
print(f"{'activity':58s} {'n/part':>7s} {'dur us/p':>9s} {'share us/p':>10s} {'share%':>7s} {'conc':>5s}")
for n, v in share.most_common(top):
    print(f"{n[:58]:58s} {cnt[n]/npart:7.2f} {dur[n]/1e3/npart:9.1f} {v/1e3/npart:10.1f} {100*v/1e9/union:6.1f}% {dur[n]/v if v else 0:5.2f}")
nsz = int(os.environ.get("COPYSIZES", "0"))
if nsz:
    for kind in ("[memcpy H2D]", "[memcpy D2H]", "[memcpy D2D]"):
        tot = sum(v * k[1] for k, v in csz.items() if k[0] == kind) / npart / 1024
        print(f"{kind}: {tot:.1f} KB per particle; top sizes (bytes, copies/part, KB/part, dur us/part):")
        for (n, nb), v in sorted(((k, v) for k, v in csz.items() if k[0] == kind), key=lambda kv: -kv[1] * kv[0][1])[:nsz]:
            print(f"    {nb:10d} {v/npart:7.2f} {v*nb/npart/1024:8.1f} {cszdur[(n, nb)]/1e3/npart:8.1f}")
