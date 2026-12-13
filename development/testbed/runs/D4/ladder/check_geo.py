#!/usr/bin/env python3
"""D4 ladder verification (b): child orientations of pass 3 (geo3) and pass 4 (geo4) are native HEALPix orientations.

Reads RELION_D4_LADDER_DUMP files (d4l_s<S>_it<iter>_p<part>.txt). For every geo line it checks:
  * pix_par_idx == pix_par_ang : the parent derived from the enumeration index (D4P3Mask::parentOf) is the
                                 parent pixel that contains the child pixel's centre (nested hierarchy holds);
  * psi_in == 1                : the child psi lies inside the parent's psi interval;
  * enum_deg < tol             : rotation distance between the geometric child and HealpixSampling::getOrientations
                                 at the child level for the same enumeration index (incl. random perturbation).
Also checks leaf counts: p3 lines == 8 * significant p2 parents' samples, p4 == 8 * significant p3 samples.
Usage: check_geo.py DUMPDIR [tol_deg=1e-3]
"""
import glob, re, sys

d = sys.argv[1]
tol = float(sys.argv[2]) if len(sys.argv) > 2 else 1e-3
files = sorted(glob.glob(d + '/d4l_s*_it*_p*.txt'))
tot = {'geo3': [0, 0, 0, 0, 0.0], 'geo4': [0, 0, 0, 0, 0.0]}  # n, idx!=ang, psi_out, enum>tol, max enum
cnt_bad = 0
for f in files:
    hdr = {}
    n = {'p2': 0, 'p3': 0, 'p4': 0}
    for line in open(f):
        if line.startswith('# pass'):
            m = re.match(r'# (pass\d) (.*)', line)
            kv = m.group(2).split()
            hdr[m.group(1)] = {kv[i]: float(kv[i + 1]) for i in range(0, len(kv) - 1, 2)}
            continue
        t = line.split()
        if not t:
            continue
        if t[0] in tot:
            r = tot[t[0]]
            v = dict(zip(t[2::2], t[3::2]))
            r[0] += 1
            r[1] += v['pix_par_idx'] != v['pix_par_ang']
            r[2] += v['psi_in'] != '1'
            e = float(v['enum_deg'])
            r[3] += e > tol
            r[4] = max(r[4], e)
        elif t[0] in n:
            n[t[0]] += 1
    # leaf counts: every significant parent sample spawns 8 children (3D)
    if 'pass2' in hdr and n['p3'] != 8 * int(hdr['pass2']['nsig']):
        cnt_bad += 1
        print('COUNT MISMATCH p3', f, n['p3'], 8 * int(hdr['pass2']['nsig']))
    if 'pass4' in hdr and n['p4'] != 8 * int(hdr['pass3']['nsig']):
        cnt_bad += 1
        print('COUNT MISMATCH p4', f, n['p4'], 8 * int(hdr['pass3']['nsig']))
print(f'files={len(files)} tol_deg={tol}')
for k, r in tot.items():
    print(f'{k}: lines={r[0]} parent_idx!=parent_ang={r[1]} psi_outside={r[2]} enum>tol={r[3]} max_enum_deg={r[4]:.3g}')
print('leaf-count mismatches:', cnt_bad)
ok = len(files) > 0 and tot['geo3'][0] > 0 and all(r[1] == 0 and r[2] == 0 and r[3] == 0 for r in tot.values()) and cnt_bad == 0
print('PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
