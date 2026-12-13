#!/usr/bin/env python3
# GPU activity unions for one rank's nsys sqlite (CUDA trace) in a window of iterations.
# Usage: busy.py <sqlite> [first_window last_window]
# Windows: the trace has no NVTX iteration ranges, so iterations are delimited by gaps in kernel activity longer
# than 150 ms (the M-step/writes between E-steps); windows are numbered from 1 (same convention as work_items.py).
import sqlite3, sys, os

db = sys.argv[1]
w0 = int(sys.argv[2]) if len(sys.argv) > 2 else 12
w1 = int(sys.argv[3]) if len(sys.argv) > 3 else 21
c = sqlite3.connect(db)
K = c.execute('select start, end from CUPTI_ACTIVITY_KIND_KERNEL order by start').fetchall()
M = c.execute('select start, end, copyKind, bytes from CUPTI_ACTIVITY_KIND_MEMCPY order by start').fetchall()
S = c.execute('select start, end from CUPTI_ACTIVITY_KIND_MEMSET order by start').fetchall()
# windows from kernel gaps
wins = []
s0 = K[0][0]; last = K[0][1]
for s, e in K[1:]:
    if s - last > 150e6:
        wins.append((s0, last)); s0 = s
    last = max(last, e)
wins.append((s0, last))
print(f'{len(wins)} windows; using {w0}-{w1}')
lo, hi = wins[w0 - 1][0], wins[w1 - 1][1]
W = hi - lo

def union(iv):
    iv = sorted((max(s, lo), min(e, hi)) for s, e in iv if e > lo and s < hi)
    out = []
    for s, e in iv:
        if out and s <= out[-1][1]:
            out[-1][1] = max(out[-1][1], e)
        else:
            out.append([s, e])
    return out

def length(u):
    return sum(e - s for s, e in u)

def inter(a, b):
    i = j = 0; t = 0
    while i < len(a) and j < len(b):
        s = max(a[i][0], b[j][0]); e = min(a[i][1], b[j][1])
        if e > s:
            t += e - s
        if a[i][1] < b[j][1]:
            i += 1
        else:
            j += 1
    return t

uk = union(K)
um = union([(s, e) for s, e, k, b in M])
uh = union([(s, e) for s, e, k, b in M if k == 1])
ud = union([(s, e) for s, e, k, b in M if k == 2])
us = union(S)
ua = union([tuple(x) for x in uk] + [tuple(x) for x in um] + [tuple(x) for x in us])
lk, lm, la = length(uk), length(um), length(ua)
print(f'window {W / 1e9:.2f} s')
print(f'kernel union      {lk / 1e9:6.2f} s ({100 * lk / W:4.1f}%)')
print(f'copy union        {lm / 1e9:6.2f} s ({100 * lm / W:4.1f}%)  H2D {length(uh) / 1e9:.2f} s, D2H {length(ud) / 1e9:.2f} s')
print(f'kernel & copy     {inter(uk, um) / 1e9:6.2f} s')
print(f'copy only         {(la - lk - length(us)) / 1e9:6.2f} s (any activity minus kernels minus memsets, approx.)')
print(f'any GPU activity  {la / 1e9:6.2f} s ({100 * la / W:4.1f}%)')
nk = sum(1 for s, e in K if lo <= s < hi)
nm = sum(1 for s, e, k, b in M if lo <= s < hi)
bh = sum(b for s, e, k, b in M if lo <= s < hi and k == 1)
bd = sum(b for s, e, k, b in M if lo <= s < hi and k == 2)
print(f'kernels {nk}, copies {nm}; H2D {bh / 1e9:.2f} GB, D2H {bd / 1e9:.2f} GB')
