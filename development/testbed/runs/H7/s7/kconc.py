#!/usr/bin/env python3
"""Kernel concurrency of one rank in a window: share of kernel-active time with >= 2 kernels in flight (any streams).
usage: kconc.py prof.sqlite T0_NS T1_NS"""
import sqlite3, sys, collections
c = sqlite3.connect(sys.argv[1]); lo, hi = int(sys.argv[2]), int(sys.argv[3])
K = c.execute('select start, end, streamId from CUPTI_ACTIVITY_KIND_KERNEL where start between ? and ?', (lo, hi)).fetchall()
ev = sorted([(s, 1) for s, e, _ in K] + [(e, -1) for s, e, _ in K])
h = collections.Counter(); n = 0; last = ev[0][0]
for t, d in ev:
    h[n] += t - last; last = t; n += d
act = sum(v for k, v in h.items() if k > 0)
print(f'{len(K)} kernels on {len({x for _,_,x in K})} streams; kernel-active {act/1e9:.2f} s of {(hi-lo)/1e9:.2f} s; '
      + ' '.join(f'{k}:{100*v/act:.1f}%' for k, v in sorted(h.items()) if k > 0))
