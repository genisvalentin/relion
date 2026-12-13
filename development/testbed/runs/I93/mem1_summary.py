#!/usr/bin/env python3
"""mem1_summary.py DIR - per-arm timing and memory-pressure table for runs/I93/mem1."""
import csv, json, math, pathlib, sys

D = pathlib.Path(sys.argv[1])
print(f"{'arm':6} {'exit':>4} {'wall':>7} {'it2-9':>7} {'res start->end':>22} {'rss_max':>7} {'hwm':>5} {'anon':>5} "
      f"{'file':>5} {'cg_scan':>9} {'refault':>9} {'majflt':>8} {'psi_mem_s':>9} {'psi_io_s':>8}")
rows = {}
for a in sorted(p for p in D.iterdir() if (p / 'summary.json').exists()):
    s = json.loads((a / 'summary.json').read_text())
    m = list(csv.DictReader(open(a / 'memmon.csv'))) if (a / 'memmon.csv').exists() else []
    m = [r for r in m if int(r['nranks']) > 0] or m

    def col(k, f=float):
        return [f(r[k]) for r in m if r[k] not in ('', 'nan')]

    def delta(k):
        v = col(k, int)
        return v[-1] - v[0] if v else -1
    res = [x for x in col('stack_res_GB') if not math.isnan(x)]
    rows[a.name] = s
    print(f"{a.name:6} {s['exit']!s:>4} {s['wall']!s:>7} {s['it2_9']:>7} "
          f"{(f'{res[0]:.1f}->{res[-1]:.1f} (min {min(res):.1f})' if res else '-'):>22} "
          f"{max(col('rss_sum_GB'), default=0):7.2f} {max(col('hwm_max_GB'), default=0):5.2f} "
          f"{max(col('cg_anon_GB'), default=0):5.2f} {max(col('cg_file_GB'), default=0):5.2f} "
          f"{delta('cg_pgscan'):9} {delta('cg_refault'):9} {delta('cg_majflt'):8} "
          f"{delta('psi_mem_cg_us')/1e6:9.2f} {delta('psi_io_host_us')/1e6:8.2f}")
print()
print('per-iteration walls (s):')
for n, s in rows.items():
    print(f"  {n:6}", ' '.join(f"{k}:{v}" for k, v in sorted(s['per_iter'].items(), key=lambda kv: int(kv[0]))))


def diff(a, b):
    if a in rows and b in rows:
        x, y = rows[a]['per_iter'], rows[b]['per_iter']
        ks = [k for k in x if k in y and 2 <= int(k) <= 9]
        d = [x[k] - y[k] for k in ks]
        print(f"  {a} - {b}: it2-9 {sum(d):+.1f} s ({sum(d)/max(len(d),1):+.1f} s/iteration over {len(d)})")


print('paired differences:')
for a, b in [('T23w', 'T13w'), ('T23w', 'T00w'), ('T23w2', 'T13w'), ('T23w2', 'T23w'), ('T23c', 'T23w'),
             ('T13c', 'T13w'), ('T23c', 'T13c'), ('R23w', 'R13w'),
             ('P23', 'P13'), ('P23b', 'P13b'), ('P00', 'P23'), ('P00', 'P13'), ('P23b', 'P23'), ('P13b', 'P13')]:
    diff(a, b)
