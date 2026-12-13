#!/usr/bin/env python3
# H10: GPU busy fraction of follower rank 1 during its own particle loop (its GPU turn) per iteration.
# usage: gpu_busy.py prof_r1.sqlite IT_LO IT_HI
# Loop span = first ONE_PARTICLE-type NVTX range start .. last end inside the "iter NNN" range.
import sqlite3, sys, os

db, lo, hi = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
if not os.path.exists(db):
    sys.exit("missing " + db)
c = sqlite3.connect(db)
strs = dict(c.execute("select id, value from StringIds"))

def nvtx_ranges():
    rows = c.execute("select start, end, text, textId from NVTX_EVENTS where end is not null and end > start").fetchall()
    for s, e, t, tid in rows:
        name = t if t is not None else strs.get(tid, "")
        yield s, e, name

iters, parts = {}, []
for s, e, n in nvtx_ranges():
    if n.startswith("iter "):
        try:
            iters[int(n.split()[1])] = (s, e)
        except ValueError:
            pass
    elif n in ("accDoExpectationOneParticle(total)", "ONE_PARTICLE", "one_particle"):
        parts.append((s, e))
if not parts:
    names = {}
    for s, e, n in nvtx_ranges():
        names[n] = names.get(n, 0) + 1
    sys.exit("no particle ranges; names: %s" % sorted(names.items(), key=lambda x: -x[1])[:15])
parts.sort()

ker = c.execute("select start, end from CUPTI_ACTIVITY_KIND_KERNEL where end > start and end - start < 5000000000").fetchall()
mem = c.execute("select start, end from CUPTI_ACTIVITY_KIND_MEMCPY where end > start and end - start < 5000000000").fetchall()
ker.sort(); mem.sort()

def clip_union(iv, a, b):
    tot, cur_s, cur_e = 0, None, None
    for s, e in iv:
        if e <= a or s >= b:
            continue
        s, e = max(s, a), min(e, b)
        if cur_e is None or s > cur_e:
            if cur_e is not None:
                tot += cur_e - cur_s
            cur_s, cur_e = s, e
        else:
            cur_e = max(cur_e, e)
    if cur_e is not None:
        tot += cur_e - cur_s
    return tot

def clip_sum(iv, a, b):
    return sum(min(e, b) - max(s, a) for s, e in iv if e > a and s < b)

print("iter  loop_s  particles  p/s     kernel_sum_s  ker_union  ker+cpy_union  busy%")
T = [0, 0, 0, 0, 0]
for it in range(lo, hi + 1):
    if it not in iters:
        continue
    a, b = iters[it]
    ps = [p for p in parts if p[0] >= a and p[1] <= b]
    if not ps:
        continue
    la, lb = ps[0][0], max(p[1] for p in ps)
    L = (lb - la) / 1e9
    ks = clip_sum(ker, la, lb) / 1e9
    ku = clip_union(ker, la, lb) / 1e9
    au = clip_union(sorted(ker + mem), la, lb) / 1e9
    print("%4d  %6.3f  %9d  %6.0f  %12.3f  %9.3f  %13.3f  %5.1f" % (it, L, len(ps), len(ps) / L, ks, ku, au, 100 * au / L))
    for i, v in enumerate((L, len(ps), ks, ku, au)):
        T[i] += v
L, n, ks, ku, au = T
if L:
    print("ALL   %6.3f  %9d  %6.0f  %12.3f  %9.3f  %13.3f  %5.1f   kernel_sum/particle %.3f ms  union/particle %.3f ms" %
          (L, n, n / L, ks, ku, au, 100 * au / L, 1e3 * ks / n, 1e3 * au / n))
