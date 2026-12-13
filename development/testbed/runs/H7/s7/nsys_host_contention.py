#!/usr/bin/env python3
"""Host-side contention report from an nsys sqlite export (RELION or any multi-threaded CUDA app).

Profile with OS-runtime tracing (works where perf-based CPU sampling is not permitted, e.g. containers):
  nsys profile -t cuda,nvtx,osrt --backtrace=dwarf -o run -f true <cmd>
  nsys export --type sqlite -f true -o run.sqlite run.nsys-rep
Then: python3 nsys_host_contention.py run.sqlite [T_LO_NS T_HI_NS]

Reports:
  1. GPU busy fraction = union of kernel intervals / kernel span (well below 100% => host-bound).
  2. Lock waits (pthread_rwlock_*/pthread_mutex_lock) attributed to the CUDA runtime call that encloses
     them on the same thread. Driver-internal frames are usually unsymbolised, so attribution by time
     containment is what names the culprit API (e.g. cudaEventCreate taking the context write lock).
  3. CUDA runtime API totals (count, mean, total) across all threads.
(Copied from the relion-cuda-workflows skill; H7-S7 adds the optional time window.)
"""
import bisect, collections, sqlite3, sys

def main(path, lo=None, hi=None, top=16):
    c = sqlite3.connect(path)
    S = dict(c.execute("select id,value from StringIds"))
    tabs = {r[0] for r in c.execute("select name from sqlite_master where type='table'")}
    win = '' if lo is None else f' where start >= {lo} and end <= {hi}'

    if 'CUPTI_ACTIVITY_KIND_KERNEL' in tabs:
        iv = c.execute("select start,end from CUPTI_ACTIVITY_KIND_KERNEL" + win + " order by start").fetchall()
        if iv:
            busy, (cs, ce) = 0, iv[0]
            for s, e in iv[1:]:
                if s > ce:
                    busy += ce - cs; cs, ce = s, e
                else:
                    ce = max(ce, e)
            busy += ce - cs
            span = iv[-1][1] - iv[0][0]
            print("GPU busy %.2f s of %.2f s kernel span = %.0f%%  (%d kernels)" % (busy/1e9, span/1e9, 100*busy/span, len(iv)))

    by = collections.defaultdict(list)
    for g, s, e, n in c.execute("select globalTid,start,end,nameId from CUPTI_ACTIVITY_KIND_RUNTIME" + win):
        by[g].append((s, e, S.get(n, '?')))
    for g in by:
        by[g].sort()
    starts = {g: [x[0] for x in v] for g, v in by.items()}

    if 'OSRT_API' in tabs:
        agg, cnt = collections.Counter(), collections.Counter()
        for g, s, e, n in c.execute("select globalTid,start,end,nameId from OSRT_API" + win):
            name = S.get(n, '?')
            if 'rwlock' not in name and 'mutex' not in name and 'cond' not in name and 'sem_' not in name and 'futex' not in name:
                continue
            api, lst = '(no CUDA API)', by.get(g)
            if lst:
                i = bisect.bisect_right(starts[g], s) - 1
                if i >= 0 and lst[i][1] >= e:
                    api = lst[i][2]
            agg[(name, api)] += e - s; cnt[(name, api)] += 1
        print("--- lock waits by enclosing CUDA call")
        for (n, a), d in agg.most_common(top):
            print("%8.2f s  n=%-7d %s inside %s" % (d/1e9, cnt[(n, a)], n, a))
        tot = collections.Counter(); tn = collections.Counter()
        for g, s, e, n in c.execute("select globalTid,start,end,nameId from OSRT_API" + win):
            name = S.get(n, '?'); tot[name] += e - s; tn[name] += 1
        print("--- OS runtime totals (all threads)")
        for n, d in tot.most_common(top):
            print("%8.2f s  n=%-7d avg %8.1f us  %s" % (d/1e9, tn[n], d/tn[n]/1e3, n))
    else:
        print("(no OSRT_API table: profile with -t osrt)")

    tot, nn = collections.Counter(), collections.Counter()
    for v in by.values():
        for s, e, n in v:
            tot[n] += e - s; nn[n] += 1
    print("--- CUDA runtime API totals (all threads)")
    for n, d in tot.most_common(top):
        print("%8.2f s  n=%-7d avg %8.1f us  %s" % (d/1e9, nn[n], d/nn[n]/1e3, n))

if __name__ == "__main__":
    a = sys.argv
    main(a[1], int(a[2]) if len(a) > 3 else None, int(a[3]) if len(a) > 3 else None)
