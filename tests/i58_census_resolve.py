#!/usr/bin/env python3
"""I58: resolve an LD_PRELOAD cuda_copy_census dump to call sites (function chain) with bytes/particle.
Usage: i58_census_resolve.py <census.tsv> <maps.txt> <exe> [nparticles=1000] [--top N]
op: 1 H2D, 2 D2H, 3 D2D, 4 other, 10 event record."""
import subprocess, sys, collections

tsv, maps, exe = sys.argv[1:4]
npart = int(sys.argv[4]) if len(sys.argv) > 4 and not sys.argv[4].startswith('-') else 1000
top = int(sys.argv[sys.argv.index('--top') + 1]) if '--top' in sys.argv else 40

base = None
for line in open(maps):
    f = line.split()
    if len(f) >= 6 and f[5].endswith(exe.split('/')[-1]) and f[2] == '00000000':
        base = int(f[0].split('-')[0], 16); break
rows = []
for line in open(tsv):
    if line.startswith('#'): continue
    f = line.rstrip('\n').split('\t')
    rows.append((int(f[0]), int(f[1]), int(f[2]), int(f[3]), [int(x, 16) for x in f[4:]]))
addrs = sorted({a - base for r in rows for a in r[4] if base <= a < base + (1 << 32)})
sym = {}
if addrs:
    out = subprocess.run(['addr2line', '-f', '-C', '-i', '-e', exe] + ['%x' % (a - 1) for a in addrs],
                         capture_output=True, text=True).stdout.splitlines()
    # with -i the number of lines per address varies; re-run one by one if needed (robust, slower)
    for a in addrs:
        o = subprocess.run(['addr2line', '-f', '-C', '-e', exe, '%x' % (a - 1)], capture_output=True, text=True).stdout.splitlines()
        fn = o[0] if o else '?'
        fn = fn.split('(')[0][-70:]
        loc = o[1].split('/')[-1] if len(o) > 1 else ''
        sym[a] = fn + ('@' + loc if loc and not loc.startswith('??') else '')
agg = collections.defaultdict(lambda: [0, 0])
for op, small, cnt, by, fr in rows:
    if op not in (1, 2): continue
    chain = []
    for a in fr:
        r = a - base
        s = sym.get(r, '<lib>')
        if s.startswith('<lib>') or 'cudaMemcpy' in s or 'CudaShortcuts' in s or 'cudaCpy' in s: continue
        chain.append(s)
    key = ('H2D' if op == 1 else 'D2H', ' <- '.join(chain[:4]))
    agg[key][0] += cnt; agg[key][1] += by
tot = collections.Counter()
for (k, c), (cnt, by) in agg.items(): tot[k] += by
print('total bytes/particle: ' + ', '.join('%s %.0f' % (k, v / npart) for k, v in tot.items()))
print('kind\tcalls/part\tbytes/part\tavg_bytes\tcall site (innermost first)')
for (k, c), (cnt, by) in sorted(agg.items(), key=lambda kv: -kv[1][1])[:top]:
    print('%s\t%.2f\t%.0f\t%.0f\t%s' % (k, cnt / npart, by / npart, by / max(cnt, 1), c))
