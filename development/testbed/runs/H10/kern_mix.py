#!/usr/bin/env python3
# H10: kernel time breakdown of follower rank 1 inside its particle loops for iterations IT_LO..IT_HI.
# usage: kern_mix.py prof_r1.sqlite IT_LO IT_HI [TOP]
import sqlite3, sys, os, collections

db, lo, hi = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
top = int(sys.argv[4]) if len(sys.argv) > 4 else 25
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
L = sum(b - a for a, b in spans) / 1e9
agg = collections.defaultdict(lambda: [0, 0, 0, 0])  # n, sum_ns, blocks_sum, grid<22
for s, e, nid, gx, gy, gz in c.execute("select start, end, shortName, gridX, gridY, gridZ from CUPTI_ACTIVITY_KIND_KERNEL where end > start and end - start < 5000000000"):
    for a, b in spans:
        if s >= a and e <= b:
            g = gx * gy * gz
            r = agg[strs.get(nid, str(nid))]
            r[0] += 1; r[1] += e - s; r[2] += g; r[3] += (g < 22)
            break
tot = sum(r[1] for r in agg.values())
print("iters %d-%d: loop %.3f s, %d particles, kernel sum %.3f s (%.3f ms/particle), %d launches (%.1f/particle)" %
      (lo, hi, L, npart, tot / 1e9, tot / 1e6 / max(npart, 1), sum(r[0] for r in agg.values()), sum(r[0] for r in agg.values()) / max(npart, 1)))
print("%-58s %8s %7s %9s %7s %9s %6s" % ("kernel", "n", "n/part", "sum_s", "share", "mean_us", "<22blk"))
for k, r in sorted(agg.items(), key=lambda x: -x[1][1])[:top]:
    print("%-58s %8d %7.2f %9.3f %6.1f%% %9.1f %5.0f%%" % (k[:58], r[0], r[0] / max(npart, 1), r[1] / 1e9, 100 * r[1] / tot, r[1] / r[0] / 1e3, 100 * r[3] / r[0]))
