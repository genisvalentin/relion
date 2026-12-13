#!/usr/bin/env python3
# H10: CUDA runtime/driver API mix of follower rank 1 inside its particle loops (iterations IT_LO..IT_HI).
# usage: api_mix.py prof_r1.sqlite IT_LO IT_HI [TOP]
import sqlite3, sys, os, collections, bisect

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
spans.sort()
starts = [a for a, b in spans]
agg = collections.defaultdict(lambda: [0, 0])
tables = [t for (t,) in c.execute("select name from sqlite_master where type='table' and name like 'CUPTI_ACTIVITY_KIND_%'")]
for tab in ("CUPTI_ACTIVITY_KIND_RUNTIME", "CUPTI_ACTIVITY_KIND_DRIVER"):
    if tab not in tables:
        continue
    for s, e, nid in c.execute("select start, end, nameId from %s where end >= start" % tab):
        i = bisect.bisect_right(starts, s) - 1
        if i >= 0 and s <= spans[i][1]:
            r = agg[strs.get(nid, str(nid))]
            r[0] += 1; r[1] += e - s
tot_n = sum(r[0] for r in agg.values()); tot_t = sum(r[1] for r in agg.values())
print("iters %d-%d: %d particles; %d API calls (%.1f/particle), %.3f s API time (%.3f ms/particle, traced)" %
      (lo, hi, npart, tot_n, tot_n / max(npart, 1), tot_t / 1e9, tot_t / 1e6 / max(npart, 1)))
print("%-44s %9s %8s %9s %8s" % ("api", "n", "n/part", "sum_s", "mean_us"))
for k, r in sorted(agg.items(), key=lambda x: -x[1][0])[:top]:
    print("%-44s %9d %8.2f %9.3f %8.2f" % (k[:44], r[0], r[0] / max(npart, 1), r[1] / 1e9, r[1] / r[0] / 1e3))
