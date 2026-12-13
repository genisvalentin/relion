#!/usr/bin/env python3
"""Launch shapes of the main per-particle kernels in the local iterations (window = iterations LO..HI by BP clusters).
usage: grid_local.py GAP LO HI prof_1.sqlite [prof_2.sqlite]
Prints per kernel: launches, blocks per launch p10/p50/p90, threads per block, mean duration, and the share of
launches with fewer blocks than the GPU has SMs (22 on the RTX 2000 Ada laptop GPU).
"""
import re
import sqlite3
import sys

GAP, LO, HI = float(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3])
NSM = 22
PAT = [('bp8', r'backproject3D_bp8'), ('fine', r'diff2_fine_pre'), ('coarse', r'diff2_coarse_v3'),
       ('wavg', r'wavg_tiled'), ('sort1tile', r'RadixSortSingleTile'), ('collect2', r'collect2jobs'),
       ('exp_fine', r'exponentiate_weights_fine'), ('fft', r'fft')]
tot = {}
for f in sys.argv[4:]:
    c = sqlite3.connect(f)
    names = dict(c.execute('select id, value from StringIds'))
    bpid = [i for i, n in names.items() if 'backproject3D_bp8' in n]
    q = ','.join(map(str, bpid))
    bp = sorted(c.execute(f'select start, end from CUPTI_ACTIVITY_KIND_KERNEL where demangledName in ({q})'))
    wins = []
    lo, hi = bp[0]
    for s, e in bp[1:]:
        if s - hi > GAP * 1e9:
            wins.append((lo, hi))
            lo, hi = s, e
        else:
            hi = max(hi, e)
    wins.append((lo, hi))
    a, b = wins[LO - 1][0], wins[HI - 1][1]
    for key, p in PAT:
        ids = [i for i, n in names.items() if re.search(p, n)]
        if not ids:
            continue
        q = ','.join(map(str, ids))
        rows = c.execute(f'select gridX*gridY*gridZ, blockX*blockY*blockZ, end-start from CUPTI_ACTIVITY_KIND_KERNEL '
                         f'where demangledName in ({q}) and start >= {a} and start <= {b}').fetchall()
        t = tot.setdefault(key, [])
        t += rows
for key, _ in PAT:
    rows = tot.get(key)
    if not rows:
        continue
    g = sorted(r[0] for r in rows)
    q = lambda x: g[min(int(x * len(g)), len(g) - 1)]
    thr = sorted(r[1] for r in rows)[len(rows) // 2]
    dur = sum(r[2] for r in rows) / len(rows) / 1e3
    small = sum(1 for x in g if x < NSM) / len(g) * 100
    print(f'{key:10s} launches {len(rows):7d}  blocks/launch p10/p50/p90 {q(0.1):6d} {q(0.5):6d} {q(0.9):6d}  '
          f'threads/block {thr:4d}  mean {dur:7.1f} us  launches with < {NSM} blocks: {small:5.1f}%')
