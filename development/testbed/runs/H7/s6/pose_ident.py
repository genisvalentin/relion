#!/usr/bin/env python3
"""Per-column text identity of two run_data.star files (particles matched by rlnImageName).
usage: pose_ident.py A.star B.star
Prints, per column, the number of particles whose value differs as text and the max |numeric difference|."""
import sys
sys.path.insert(0, '/opt/relion-opt-tools/testbed/tools')
import starfile_np as sfp  # noqa: E402

COLS = ['rlnAngleRot', 'rlnAngleTilt', 'rlnAnglePsi', 'rlnOriginXAngst', 'rlnOriginYAngst',
        'rlnMaxValueProbDistribution', 'rlnNrOfSignificantSamples', 'rlnLogLikeliContribution', 'rlnNormCorrection']
POSE = set(COLS[:5])


def load(path):
    sf = sfp.read_star(path)
    blk = sf.block('particles') or sf.block('data_particles')
    lp = blk.first_loop
    idx = {c.lstrip('_'): i for i, c in enumerate(lp.columns)}
    iname = idx['rlnImageName']
    rows = {r[iname]: r for r in lp.tokens}
    return idx, rows


ia, ra = load(sys.argv[1])
ib, rb = load(sys.argv[2])
common = sorted(set(ra) & set(rb))
print(f'particles: {len(ra)} vs {len(rb)}, common {len(common)}')
pose_diff = 0
for c in COLS:
    if c not in ia or c not in ib:
        continue
    nd, mx = 0, 0.0
    for k in common:
        va, vb = ra[k][ia[c]], rb[k][ib[c]]
        if va != vb:
            nd += 1
            try:
                mx = max(mx, abs(float(va) - float(vb)))
            except ValueError:
                pass
    if c in POSE:
        pose_diff += nd
    print(f'  {c:30s} differ {nd:6d}  max|d| {mx:.3e}')
print(f'POSE_IDENTICAL={1 if pose_diff == 0 and len(common) == len(ra) == len(rb) else 0}')
