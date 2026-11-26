#!/usr/bin/env python3
"""D4 mover L2 row check (C1 only): output streak per input residue class (row % 5) and output rlnD4MoverPrevAngleChange
vs an independent recomputation of RELION's per-particle angle change (mean over the three Euler axes of the angle
between the old and new rotation-matrix rows, HealpixSampling::calculateAngularDistance with the identity symmetry).
Usage: d4m_rows_check.py INPUT.star OUTPUT_data.star"""
import sys, math
from collections import Counter, defaultdict
def table(p):
    L = open(p).read().split('\n'); i = L.index('data_particles'); cols = []; rows = []
    for l in L[i:]:
        if l.startswith('_rln'): cols.append(l.split()[0]); continue
        if cols and l.strip() and not l.startswith('loop_'): rows.append(l.split())
    return cols, rows
def E(rot, tilt, psi):  # RELION Euler_angles2matrix (ZYZ)
    a, b, g = map(math.radians, (rot, tilt, psi))
    ca, sa, cb, sb, cg, sg = math.cos(a), math.sin(a), math.cos(b), math.sin(b), math.cos(g), math.sin(g)
    cc, cs, sc, ss = cb * ca, cb * sa, sb * ca, sb * sa
    return [[cg * cc - sg * sa, cg * cs + sg * ca, -cg * sb], [-sg * cc - cg * sa, -sg * cs + cg * ca, sg * sb], [sc, ss, cb]]
def dist(a, b):
    A, B = E(*a), E(*b); s = 0
    for i in range(3):
        d = sum(A[i][k] * B[i][k] for k in range(3)); s += math.degrees(math.acos(max(-1., min(1., d))))
    return s / 3
ci, ri = table(sys.argv[1]); co, ro = table(sys.argv[2])
g = lambda c, r, n: r[c.index(n)]
by = defaultdict(Counter); maxdev = 0
for i, (a, b) in enumerate(zip(ri, ro)):
    by[i % 5][int(g(co, b, '_rlnD4MoverStreak'))] += 1
    old = [float(g(ci, a, x)) for x in ('_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi')]
    new = [float(g(co, b, x)) for x in ('_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi')]
    maxdev = max(maxdev, abs(dist(new, old) - float(g(co, b, '_rlnD4MoverPrevAngleChange'))))
for k in sorted(by): print(f'residue {k}: output streak counts {dict(by[k])}')
print(f'max |logged prev change - recomputed| = {maxdev:.3g} deg over {len(ro)} particles')
