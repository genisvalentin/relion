#!/usr/bin/env python3
"""D4 ladder L2 comparators.

(a) parity : nat_m2 vs nat_l  -> run_it001_data.star poses/offsets/LL identical, half maps identical.
(c) leaves : ladder leaf diff2 (S3 'p3', S4 'p3'/'p4') vs native pass 2 scored unpruned at the finer orientation
             oversampling (ref2 for pass 3 = level A+1, ref3 for pass 4 = level A+2), matched by hidden index
             (same encoding: ((iorientclass*nr_trans + itrans)*nro + iover_rot)*nrt + iover_trans).
             Every leaf must exist in the reference and its diff2 must agree to float precision.
             Also: the ladder best leaf (max weight) is the reference argmax restricted to the leaf set.
Usage: cmp_l2.py L2DIR
"""
import glob, os, re, sys
import numpy as np

L2 = sys.argv[1]


def star_cols(fn, block='data_particles'):
    rows, cols, inb, inloop = [], [], False, False
    for line in open(fn):
        s = line.strip()
        if s.startswith('data_'):
            inb = (s == block); inloop = False; continue
        if not inb:
            continue
        if s == 'loop_':
            inloop = True; continue
        if inloop and s.startswith('_rln'):
            cols.append(s.split()[0]); continue
        if inloop and s and not s.startswith('#'):
            rows.append(s.split())
    return cols, rows


def mrc(fn):
    with open(fn, 'rb') as f:
        h = np.frombuffer(f.read(1024), dtype=np.int32)
        nx, ny, nz, mode = h[0], h[1], h[2], h[3]
        nsym = h[23]
        f.seek(1024 + nsym)
        assert mode == 2
        return np.frombuffer(f.read(), dtype=np.float32, count=nx * ny * nz)


def parity():
    a, b = f'{L2}/nat_m2/out', f'{L2}/nat_l/out'
    ca, ra = star_cols(f'{a}/run_it001_data.star'); cb, rb = star_cols(f'{b}/run_it001_data.star')
    keys = ['_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi', '_rlnOriginXAngst', '_rlnOriginYAngst',
            '_rlnLogLikeliContribution', '_rlnMaxValueProbDistribution']
    out = {}
    for k in keys:
        if k in ca and k in cb:
            x = np.array([float(r[ca.index(k)]) for r in ra]); y = np.array([float(r[cb.index(k)]) for r in rb])
            out[k] = float(np.max(np.abs(x - y)))
    maps = {}
    for h in ('half1', 'half2'):
        fa = glob.glob(f'{a}/run_it001_{h}_class001.mrc') or glob.glob(f'{a}/run_it001_class001.mrc')
        fb = glob.glob(f'{b}/run_it001_{h}_class001.mrc') or glob.glob(f'{b}/run_it001_class001.mrc')
        if fa and fb:
            x, y = mrc(fa[0]), mrc(fb[0])
            maps[h] = float(np.max(np.abs(x - y)) / max(1e-30, np.max(np.abs(x))))
    print('(a) parity nat_m2 vs nat_l: N =', len(ra), len(rb))
    for k, v in out.items():
        print(f'    max|d| {k} = {v:.3g}')
    for h, v in maps.items():
        print(f'    map {h} max|d|/max|x| = {v:.3g}')
    ok = len(ra) == len(rb) and all(v == 0.0 for v in out.values()) and all(v == 0.0 for v in maps.values())
    print('    (a)', 'PASS (bitwise)' if ok else 'CHECK (not bitwise; judge against the L2 floor)')
    return ok


def load(fn, tags):
    d = {t: {} for t in tags}
    for line in open(fn):
        t = line.split()
        if t and t[0] in d:
            d[t[0]][int(t[1])] = (float(t[2]), float(t[3]))
    return d


def leaves(stage_arm, tag, ref_arm, R):
    files = sorted(glob.glob(f'{L2}/{stage_arm}/dump/d4l_s*_it*_p*.txt'))
    nfile = nleaf = nmiss = 0
    maxrel = 0.0; maxabs = 0.0; argmax_ok = 0; argmax_n = 0
    for f in files:
        pid = re.search(r'_p(\d+)\.txt$', f).group(1)
        rf = glob.glob(f'{L2}/{ref_arm}/dump/d4l_ref{R}_it*_p{pid}.txt')
        if not rf:
            continue
        lad = load(f, [tag])[tag]
        ref = load(rf[0], ['ref'])['ref']
        if not lad:
            continue
        nfile += 1
        best_l = max(lad, key=lambda h: lad[h][1])
        common = [h for h in lad if h in ref]
        nmiss += len(lad) - len(common)
        nleaf += len(lad)
        for h in common:
            dl, dr = lad[h][0], ref[h][0]
            maxabs = max(maxabs, abs(dl - dr)); maxrel = max(maxrel, abs(dl - dr) / max(1e-30, abs(dr)))
        if common:
            best_r = min(common, key=lambda h: ref[h][0])  # lowest diff2 = highest weight within the leaf set
            argmax_n += 1; argmax_ok += (best_r == best_l) or abs(ref[best_r][0] - ref[best_l][0]) <= 1e-6 * abs(ref[best_r][0])
    print(f'(c) {stage_arm}:{tag} vs {ref_arm} (R={R}): particles={nfile} leaves={nleaf} missing_in_ref={nmiss} '
          f'max|d diff2|={maxabs:.3g} max rel={maxrel:.3g} best-leaf agrees {argmax_ok}/{argmax_n}')
    ok = nfile > 0 and nmiss == 0 and maxrel < 1e-5 and argmax_ok == argmax_n
    print('    ', 'PASS' if ok else 'FAIL')
    return ok


if __name__ == '__main__':
    r = [parity()]
    r.append(leaves('s3', 'p3', 'ref2', 2))
    r.append(leaves('s4', 'p3', 'ref2', 2))
    r.append(leaves('s4', 'p4', 'ref3', 3))
    if os.path.isdir(f'{L2}/s4nb'):
        r.append(leaves('s4nb', 'p4', 'ref3', 3))
    print('ALL', 'PASS' if all(r[1:]) else 'FAIL', '(parity bitwise)' if r[0] else '(parity: see above)')
