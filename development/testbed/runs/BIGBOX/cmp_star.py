#!/usr/bin/env python3
"""Compare two RELION data STAR files particle by particle (same order). Usage: cmp_star.py A B [C D ...] pairs."""
import sys, math

def load(fn):
    L = open(fn).read().split('\n')
    i = max(k for k, l in enumerate(L) if l.startswith('data_particles'))
    hdr, rows = [], []
    for l in L[i:]:
        if l.startswith('_rln'): hdr.append(l.split()[0])
        elif hdr and l.strip() and not l.startswith(('loop_', '#')): rows.append(l.split())
    return hdr, rows

def cmp(a, b):
    ha, ra = load(a); hb, rb = load(b)
    assert ha == hb and len(ra) == len(rb), 'layout differs'
    out = []
    for j, h in enumerate(ha):
        nd = 0; mx = 0.
        for x, y in zip(ra, rb):
            if x[j] != y[j]:
                nd += 1
                try: mx = max(mx, abs(float(x[j]) - float(y[j])))
                except ValueError: mx = float('nan')
        if nd: out.append(f"{h}={nd}(max {mx:.3g})")
    return len(ra), out

args = sys.argv[1:]
for k in range(0, len(args), 2):
    n, out = cmp(args[k], args[k + 1])
    print(f"{args[k]} vs {args[k+1]}: {n} particles; differing: {', '.join(out) if out else 'none'}")
