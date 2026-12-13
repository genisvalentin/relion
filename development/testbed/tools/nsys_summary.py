"""Summarise an nsys sqlite export: GPU busy (kernel union) inside the E-step NVTX/kernel span, top kernels, memcpy, API calls, top NVTX ranges."""
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
iv = sorted(c.execute("select start,end from CUPTI_ACTIVITY_KIND_KERNEL").fetchall())
t0, t1 = iv[0][0], max(e for _, e in iv)
busy = 0; cs, ce = iv[0]
for s, e in iv[1:]:
    if s > ce: busy += ce - cs; cs, ce = s, e
    else: ce = max(ce, e)
busy += ce - cs
print('kernel span %.2fs  busy(union) %.2fs = %.1f%%  n_kernels %d' % ((t1 - t0) / 1e9, busy / 1e9, 100 * busy / (t1 - t0), len(iv)))
for r in c.execute("select s.value, sum(k.end-k.start)/1e9 t, count(*) n, avg(k.end-k.start)/1e3 from CUPTI_ACTIVITY_KIND_KERNEL k join StringIds s on k.shortName=s.id group by s.value order by t desc limit 10"):
    print('  K %-40s %7.3fs %7d  avg %8.1fus' % (r[0][:40], r[1], r[2], r[3]))
for r in c.execute("select copyKind, sum(bytes)/1e6, sum(end-start)/1e9, count(*) from CUPTI_ACTIVITY_KIND_MEMCPY group by copyKind"):
    print('  memcpy kind %s: %.1f MB %.3fs n=%d' % r)
for r in c.execute("select s.value, sum(r.end-r.start)/1e9 t, count(*) from CUPTI_ACTIVITY_KIND_RUNTIME r join StringIds s on r.nameId=s.id group by s.value order by t desc limit 8"):
    print('  API %-36s %7.2fs %7d' % (r[0][:36], r[1], r[2]))
try:
    for r in c.execute("select coalesce(text,(select value from StringIds where id=textId)) nm, sum(end-start)/1e9 t, count(*) from NVTX_EVENTS where end>start group by nm order by t desc limit 25"):
        print('  NVTX %-36s %8.2fs %7d' % (str(r[0])[:36], r[1], r[2]))
except Exception as e: print('nvtx', e)
