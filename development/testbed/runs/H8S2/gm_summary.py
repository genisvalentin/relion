#!/usr/bin/env python3
# H8-S2 / H7: GPU metrics (nsys --gpu-metrics-devices) averaged over follower rank 1's particle loops (its GPU turn in
# local-search iterations) per iteration window. usage: gm_summary.py prof_r1.sqlite IT_LO IT_HI
import sqlite3, sys, os, bisect, collections

db, lo, hi = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
if not os.path.exists(db):
    sys.exit("missing " + db)
c = sqlite3.connect(db)
strs = dict(c.execute("select id, value from StringIds"))
names = {mid: n for (mid, n) in c.execute("select metricId, metricName from TARGET_INFO_GPU_METRICS")}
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
spans = []
for it in range(lo, hi + 1):
    if it not in iters:
        continue
    a, b = iters[it]
    ps = [p for p in parts if p[0] >= a and p[1] <= b]
    if ps:
        spans.append((min(p[0] for p in ps), max(p[1] for p in ps)))
spans.sort()
starts = [a for a, b in spans]
acc = collections.defaultdict(lambda: [0.0, 0])
for ts, mid, v in c.execute("select timestamp, metricId, value from GPU_METRICS"):
    i = bisect.bisect_right(starts, ts) - 1
    if i >= 0 and ts <= spans[i][1]:
        r = acc[mid]; r[0] += v; r[1] += 1
print("iterations %d-%d, %d loop spans, %.2f s" % (lo, hi, len(spans), sum(b - a for a, b in spans) / 1e9))
for mid in sorted(acc):
    s, n = acc[mid]
    print("  %-55s mean %10.2f   (n=%d)" % (names.get(mid, str(mid)), s / n, n))
