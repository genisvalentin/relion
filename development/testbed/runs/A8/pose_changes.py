#!/usr/bin/env python3
"""List particles whose pose/offset differs between two run_it001_data.star files (same particle order), with LL, pmax, nsig."""
import sys
def rd(f):
    hdr, rows, inloop = [], [], False
    for l in open(f):
        s = l.strip()
        if s.startswith('data_particles'): inloop = True; continue
        if inloop and s.startswith('_rln'): hdr.append(s.split()[0]); continue
        if inloop and hdr and s and not s.startswith(('loop_', '#', 'data_')): rows.append(s.split())
    return {k: i for i, k in enumerate(hdr)}, rows
ha, ra = rd(sys.argv[1]); hb, rb = rd(sys.argv[2])
pose = ['_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi', '_rlnOriginXAngst', '_rlnOriginYAngst']
for n, (x, y) in enumerate(zip(ra, rb)):
    if any(x[ha[c]] != y[hb[c]] for c in pose):
        g = lambda r, h, c: float(r[h[c]])
        print(f"particle {n}: A rot/tilt/psi {x[ha['_rlnAngleRot']]}/{x[ha['_rlnAngleTilt']]}/{x[ha['_rlnAnglePsi']]} "
              f"B {y[hb['_rlnAngleRot']]}/{y[hb['_rlnAngleTilt']]}/{y[hb['_rlnAnglePsi']]} | LL A {g(x,ha,'_rlnLogLikeliContribution'):.1f} "
              f"B {g(y,hb,'_rlnLogLikeliContribution'):.1f} (B-A {g(y,hb,'_rlnLogLikeliContribution')-g(x,ha,'_rlnLogLikeliContribution'):+.2f}) | "
              f"pmax A {g(x,ha,'_rlnMaxValueProbDistribution'):.3f} B {g(y,hb,'_rlnMaxValueProbDistribution'):.3f} | "
              f"nsig A {x[ha['_rlnNrOfSignificantSamples']]} B {y[hb['_rlnNrOfSignificantSamples']]}")
