#!/usr/bin/env python3
"""Compare per-kernel GPU time between two nsys replay arms (cuda_gpu_kern_sum CSVs of the follower ranks).
usage: compare_kern.py ARM_A_DIR ARM_B_DIR [pattern ...]
Sums every prof_<rank>_cuda_gpu_kern_sum.csv with rank >= 1 per arm; prints total time and instances for each
kernel-name pattern (substring, case-sensitive) and for all kernels, plus the B/A ratio."""
import csv, glob, os, sys

def load(d):
    tot = {}
    for f in sorted(glob.glob(os.path.join(d, 'prof_*_cuda_gpu_kern_sum.csv'))):
        rank = os.path.basename(f).split('_')[1]
        if rank == '0':
            continue
        with open(f, newline='') as fh:
            rows = list(csv.reader(fh))
        hdr = None
        for r in rows:
            if r and r[0].startswith('Time'):
                hdr = r; continue
            if hdr is None or len(r) < len(hdr):
                continue
            rec = dict(zip(hdr, r))
            name = rec.get('Name', '')
            t = float(rec.get('Total Time (ns)', 0) or 0)
            n = int(float(rec.get('Instances', 0) or 0))
            a = tot.setdefault(name, [0.0, 0])
            a[0] += t; a[1] += n
    return tot

def main():
    A, B = load(sys.argv[1]), load(sys.argv[2])
    pats = sys.argv[3:] or ['diff2_fine', 'wavg', 'diff2_coarse', 'backproject', 'exponentiate', 'sort', 'Radix']
    def summ(T, p):
        t = sum(v[0] for k, v in T.items() if p in k); n = sum(v[1] for k, v in T.items() if p in k)
        return t / 1e9, n
    print(f"{'pattern':<16} {'A s':>9} {'A n':>9} {'B s':>9} {'B n':>9} {'B/A':>7}")
    for p in pats + ['']:
        ta, na = summ(A, p); tb, nb = summ(B, p)
        print(f"{(p or 'ALL'):<16} {ta:9.3f} {na:9d} {tb:9.3f} {nb:9d} {tb / ta if ta else float('nan'):7.3f}")
    print('\nlargest kernels (A), with B:')
    for k, v in sorted(A.items(), key=lambda kv: -kv[1][0])[:12]:
        b = B.get(k, [0.0, 0])
        print(f"  {v[0]/1e9:8.3f} s {v[1]:8d}  ->  {b[0]/1e9:8.3f} s {b[1]:8d}  {b[0]/v[0] if v[0] else 0:6.3f}  {k[:90]}")

if __name__ == '__main__':
    main()
