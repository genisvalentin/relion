"""Coarse-diff2 kernel statistics from an nsys sqlite export.
Usage: python3 d2c_nsys.py X.sqlite [n_particles=1000]
Counts all kernels whose name contains 'diff2_coarse' plus the d2c prep kernel; reports totals and ms/particle."""
import sqlite3, sys, collections
db = sys.argv[1]
npart = int(sys.argv[2]) if len(sys.argv) > 2 else 1000
c = sqlite3.connect(db)
rows = c.execute("""select s.value, k.end-k.start, k.gridX, k.gridY, k.gridZ, k.blockX, k.registersPerThread, k.staticSharedMemory
                    from CUPTI_ACTIVITY_KIND_KERNEL k join StringIds s on k.demangledName=s.id""").fetchall()
tot_all = sum(r[1] for r in rows)
agg = collections.OrderedDict()
for name, d, gx, gy, gz, bx, regs, smem in rows:
    if 'diff2_coarse' in name or 'd2c_tiled' in name:
        short = name.split('(')[0][-110:]
        a = agg.setdefault(short, [0, 0, collections.Counter(), regs, smem, bx])
        a[0] += d; a[1] += 1; a[2][(gx, gy, gz)] += 1
tot = 0
for k, (d, n, grids, regs, smem, bx) in agg.items():
    tot += d
    print('%-110s n=%6d  %8.3f s  %7.3f ms/part  avg %8.1f us  regs %d smem %d blk %d  grids %s' % (
        k, n, d / 1e9, d / 1e6 / npart, d / n / 1e3, regs, smem, bx, grids.most_common(3)))
print('TOTAL d2c (incl. prep) %.3f s = %.3f ms/particle; all kernels %.3f s; d2c share %.1f%%' % (
    tot / 1e9, tot / 1e6 / npart, tot_all / 1e9, 100 * tot / tot_all))
