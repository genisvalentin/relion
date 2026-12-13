#!/usr/bin/env python3
# H14: CUDA runtime API census of follower rank 1's particle loops (iterations IT_LO..IT_HI): calls and wall time per
# API function per particle, summed over all threads of the process, plus the busy fraction of the process's API time.
# Particles = NVTX "accDoExpectationOneParticle(total)" ranges inside the "iter NNN" ranges (A2 global iterations
# count 3 scopes per particle: pass PER_PART=3 to report per real particle).
# usage: api_census.py prof_r1.sqlite IT_LO IT_HI [TOP]
import sqlite3, sys, os, collections, bisect

db, lo, hi = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
top = int(sys.argv[4]) if len(sys.argv) > 4 else 30
per_part = float(os.environ.get("PER_PART", "1"))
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
nreal = npart / per_part
calls = collections.Counter(); dur = collections.Counter(); threads = set()
rows = c.execute("select start, end, nameId, globalTid from CUPTI_ACTIVITY_KIND_RUNTIME where end >= start and end - start < 5000000000").fetchall()
rows.sort()
starts = [r[0] for r in rows]
for a, b in spans:
    i0 = bisect.bisect_left(starts, a); i1 = bisect.bisect_left(starts, b)
    for s, e, nid, tid in rows[i0:i1]:
        n = strs.get(nid, str(nid))
        n = n.split("_v")[0] if n.startswith("cuda") else n
        calls[n] += 1; dur[n] += min(e, b) - s; threads.add(tid)
tot_c = sum(calls.values()); tot_d = sum(dur.values()) / 1e9
print(f"iters {lo}-{hi}: {npart} particle scopes ({nreal:.0f} particles), loop {loop:.3f} s, {len(threads)} threads with API calls")
print(f"API calls {tot_c} ({tot_c / nreal:.1f}/particle), API time {tot_d:.3f} thread-s ({tot_d / nreal * 1e6:.1f} us/particle; "
      f"{tot_d / loop:.2f} threads busy in API on average)")
print(f"{'function':42s} {'calls/p':>8s} {'us/p':>9s} {'us/call':>8s}")
for n, k in sorted(dur.items(), key=lambda kv: -kv[1])[:top]:
    print(f"{n[:42]:42s} {calls[n] / nreal:8.2f} {k / 1e3 / nreal:9.1f} {k / 1e3 / calls[n]:8.2f}")
