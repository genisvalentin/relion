#!/usr/bin/env python3
"""cls_partcmp.py RUN_A RUN_B ITER - per-particle comparison of two classification runs at one iteration
(same particles, same references going in): class agreement, MaxValueProbDistribution, LogLikeliContribution,
NormCorrection, origin and angle columns (must be unchanged with --skip_align)."""
import sys
import numpy as np

def loop(path, block='data_particles'):
    L = open(path).read().split('\n')
    i = next(k for k, l in enumerate(L) if l.strip() == block)
    k = i + 1
    while not L[k].startswith('loop_'):
        k += 1
    k += 1
    cols = []
    while L[k].startswith('_'):
        cols.append(L[k].split()[0]); k += 1
    rows = []
    while k < len(L) and L[k].strip() and not L[k].startswith('data_'):
        rows.append(L[k].split()); k += 1
    return cols, rows

a, b, it = sys.argv[1], sys.argv[2], int(sys.argv[3])
ca, ra = loop(f'{a}/run_it{it:03d}_data.star')
cb, rb = loop(f'{b}/run_it{it:03d}_data.star')
ka = {r[ca.index('_rlnImageName')]: r for r in ra}
kb = {r[cb.index('_rlnImageName')]: r for r in rb}
keys = sorted(set(ka) & set(kb))
print(f'{a.split("/")[-1]} vs {b.split("/")[-1]} it{it}: n={len(keys)}')
def col(name, rows, cols):
    return np.array([float(r[cols.index(name)]) for r in rows])
A = [ka[k] for k in keys]; B = [kb[k] for k in keys]
cl_a, cl_b = col('_rlnClassNumber', A, ca), col('_rlnClassNumber', B, cb)
print(f'  same class: {np.mean(cl_a == cl_b) * 100:.2f}%')
for name in ['_rlnMaxValueProbDistribution', '_rlnLogLikeliContribution', '_rlnNormCorrection',
             '_rlnOriginXAngst', '_rlnOriginYAngst', '_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi']:
    if name in ca and name in cb:
        x, y = col(name, A, ca), col(name, B, cb)
        d = np.abs(x - y)
        print(f'  {name:32s} max|d| {d.max():.4g}  median|d| {np.median(d):.4g}  mean A {x.mean():.6g} B {y.mean():.6g}')
