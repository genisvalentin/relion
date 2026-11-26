#!/usr/bin/env python3
"""Host-side correctness check of RELION_D4_PASS3 debug dumps (RELION_D4_PASS3_DUMP=<dir>).

For every dumped particle (one file each, written by d4p3RunPass3) it verifies, independently of the C++ code:
  1. normalisation: sum over all pass-3 leaves of w/sum_weight == 1, and the significant leaves (w >= threshold)
     carry >= adaptive_fraction of the mass;
  2. partition: the parents of the pass-3 leaves are exactly the significant pass-2 samples (orientation parent x
     translation), every significant pass-2 sample has exactly nro3/nro2 children with distinct level-(A+1) rot
     indices, and no leaf sits under a non-significant pass-2 sample;
  3. prior volume: for every leaf and its parent sample, (log w3 + diff2_3) - (log w2 + diff2_2) is the same constant
     (= log prior(child) - log prior(parent) + per-pass constants), i.e. every child carries the same fraction of its
     parent's prior; with n children per parent this is parent/n after the single normalisation;
  4. geometry (dumped coarse cell of the best leaf, unperturbed HEALPix): for every level-(A+1) index k the level-A
     pixel that contains the child's centre (Healpix ang2pix) equals the pixel of its recorded parent, the child's psi
     lies inside the parent's psi interval, and getOrientations' angles equal the re-derived child orientation
     (enumeration order); hence the best pass-3 orientation lies in its parent's cell. The best leaf's parent sample
     must also be significant in pass 2. (Nearest level-A centre by rotation distance is reported for information
     only: HEALPix cells are not Voronoi cells.)
  5. orientational prior (dumped 'prior' lines: the pdf the native weight conversion uses for each coarse orientation
     of a parent, i.e. pdf_direction in global searches, directions_prior x psi_prior in local searches): within each
     translation (same offset prior), (log w + diff2 - log prior(coarse orientation)) is constant over all significant
     pass-2 samples and, separately, over all pass-3 leaves, so pass 2 gives each oversampled orientation its coarse
     parent's prior density and every pass-3 child carries that same density. Also reports the log-prior range over the
     parents (non-zero in local searches, so 3 and 5 are not vacuous there).
Usage: d4p3_check.py DUMP_DIR [--fraction 0.999] [--json out.json]
"""
import sys, glob, math, json, argparse
import numpy as np

def euler2mat(rot, tilt, psi):
    a, b, g = np.deg2rad([rot, tilt, psi])
    ca, sa, cb, sb, cg, sg = np.cos(a), np.sin(a), np.cos(b), np.sin(b), np.cos(g), np.sin(g)
    cc, cs, sc, ss = cb * ca, cb * sa, sb * ca, sb * sa
    return np.array([[cg * cc - sg * sa, cg * cs + sg * ca, -cg * sb],
                     [-sg * cc - cg * sa, -sg * cs + cg * ca, sg * sb],
                     [sc, ss, cb]])

def rotdist(A, B):
    c = (np.trace(A @ B.T) - 1) / 2
    return math.degrees(math.acos(max(-1., min(1., c))))

def parse(fn):
    d = {'p2': [], 'p3': [], 'cell2': {}, 'cell3': {}, 'geo': [], 'prior': {}}
    for l in open(fn):
        t = l.split()
        if not t: continue
        if t[0] == '#':
            kv = t[1:]
            tag = kv[0] if kv[0] in ('pass2', 'pass3') else 'hdr'
            if tag != 'hdr': kv = kv[1:]
            for i in range(0, len(kv) - 1, 2):
                d[f'{tag}.{kv[i]}'] = float(kv[i + 1])
        elif t[0] == 'best':
            kv = dict(zip(t[1:-4:2], t[2:-4:2])); d['best'] = {k: int(v) for k, v in kv.items()}
            d['best']['angles'] = tuple(map(float, t[-3:]))
        elif t[0] == 'cell2':
            d['cell2'][int(t[1])] = tuple(map(float, t[2:5]))
        elif t[0] == 'cell3':
            d['cell3'][int(t[1])] = (int(t[3]), tuple(map(float, t[4:7])))
        elif t[0] == 'geo':
            kv = dict(zip(t[2::2], t[3::2])); kv['k'] = t[1]; d['geo'].append(kv)
        elif t[0] == 'prior':
            d['prior'][int(t[1])] = float(t[2])
        elif t[0] == 'p2':
            d['p2'].append((int(t[1]), float(t[2]), float(t[3])))
        elif t[0] == 'p3':
            d['p3'].append((int(t[1]), float(t[2]), float(t[3])))
    return d

def check(fn, frac):
    d = parse(fn)
    nro2, nro3, nrt = int(d['hdr.nro2']), int(d['hdr.nro3']), int(d['hdr.nrt'])
    nchild = nro3 // nro2
    r = {'file': fn.rsplit('/', 1)[-1], 'iter': int(d['hdr.iter']), 'part_id': int(d['hdr.part_id'])}
    # 1. normalisation
    f32 = np.float32
    w3 = np.array([x[2] for x in d['p3']], dtype=np.float32); S3 = d['pass3.sum_weight']; sig3 = f32(d['pass3.significant_weight'])
    r['sum_all_over_sumw'] = float(w3.astype(np.float64).sum() / S3)
    r['sum_sig_over_sumw'] = float(w3[w3 >= sig3].astype(np.float64).sum() / S3)
    r['n_leaves'] = len(w3); r['n_sig_leaves'] = int((w3 >= sig3).sum())
    r['pmax3'] = float(d['pass3.max_weight'] / S3)
    w2 = np.array([x[2] for x in d['p2']], dtype=np.float32); S2 = d['pass2.sum_weight']; sig2 = f32(d['pass2.significant_weight'])
    r['pmax2'] = float(w2.max() / S2)
    # 2. partition
    def dec(h, nro):
        it = h % nrt; h //= nrt; ior = h % nro; ih = h // nro
        return ih, ior, it
    sig2set = {}
    for h, dd, w in d['p2']:
        if f32(w) >= sig2 and f32(w) > 0:
            ih, ior, it = dec(h, nro2); sig2set[(ih, ior, it)] = (dd, w)
    children = {}
    parent_of = {k: v[0] for k, v in d['cell3'].items()}  # recorded parentOf for every level-(A+1) index
    leafpar = []
    for h, dd, w in d['p3']:
        ih, ior3, it = dec(h, nro3); key = (ih, parent_of[ior3], it)
        children.setdefault(key, set()).add(ior3); leafpar.append((key, dd, w))
    r['n_sig2'] = len(sig2set); r['n_parent_samples_of_leaves'] = len(children)
    r['parents_equal_sig2'] = set(children) == set(sig2set)
    r['all_have_nchild'] = all(len(v) == nchild for v in children.values())
    r['parent_orients'] = len({(k[0] // int(d['hdr.nr_trans']), k[1]) for k in sig2set})
    # 3. prior volume: D = (log w3 + diff3) - (log w2 + diff2) constant
    D = [math.log(w) + dd - (math.log(sig2set[k][1]) + sig2set[k][0]) for k, dd, w in leafpar
         if w > 0 and k in sig2set and sig2set[k][1] > 0]
    D = np.array(D); med = float(np.median(D))
    r['prior_D_n'] = len(D); r['prior_D_maxdev'] = float(np.abs(D - med).max()) if len(D) else None
    # aggregated child mass per parent vs parent mass (informational)
    m3 = {}
    for k, dd, w in leafpar: m3[k] = m3.get(k, 0.) + w / S3
    best2 = max(sig2set, key=lambda k: sig2set[k][1])
    r['best2_parent_mass2'] = float(sig2set[best2][1] / S2); r['best2_parent_mass3'] = float(m3.get(best2, 0.))
    # 5. orientational prior per coarse orientation, checked within translation groups
    ntr = int(d['hdr.nr_trans'])
    r['prior_mode'] = int(d.get('hdr.prior_mode', -1))
    if d['prior']:
        lp = {k: math.log(v) for k, v in d['prior'].items() if v > 0}
        s2 = [((k[0], k[2]), math.log(w) + dd - lp[k[0] // ntr]) for k, (dd, w) in sig2set.items() if w > 0]
        s3 = [((k[0], k[2]), math.log(w) + dd - lp[k[0] // ntr]) for k, dd, w in leafpar if w > 0]
        # group key: (itrans_local, iovertrans) = (ihidden % nr_trans, iover_trans)
        def dev(samples):
            g = {}
            for (ih, it), val in samples:
                g.setdefault((ih % ntr, it), []).append(val)
            devs = [max(v) - min(v) for v in g.values() if len(v) > 1]
            return (max(devs) if devs else 0.), sum(len(v) for v in g.values() if len(v) > 1)
        r['prior2_dev'], r['prior2_n'] = dev(s2)
        r['prior3_dev'], r['prior3_n'] = dev(s3)
        par_or = {k[0] // ntr for k in sig2set}
        r['prior_missing'] = sum(1 for o in par_or if o not in lp)
        vals = [lp[o] for o in par_or if o in lp]
        r['prior_logrange'] = (max(vals) - min(vals)) if vals else 0.
    else:
        r['prior2_dev'] = r['prior3_dev'] = r['prior_logrange'] = None; r['prior2_n'] = r['prior3_n'] = 0; r['prior_missing'] = None
    # 4. geometry
    c2 = {k: euler2mat(*v) for k, v in d['cell2'].items()}
    near_bad = 0
    for k3, (par, ang) in d['cell3'].items():
        M = euler2mat(*ang); dists = {k: rotdist(M, c2[k]) for k in c2}
        if min(dists, key=dists.get) != par: near_bad += 1
    r['info_nearest_centre_differs'] = near_bad
    geo = d['geo']
    bad = sum(1 for g in geo if g['pix2_idx'] != g['pix2_ang'] or g['psi_in'] != '1' or float(g['enum_deg']) > 1e-3)
    r['geo_n'] = len(geo); r['cell_children_misassigned'] = bad if geo else None
    r['enum_max_deg'] = max(float(g['enum_deg']) for g in geo) if geo else None
    b = d['best']; M = euler2mat(*b['angles']); dists = {k: rotdist(M, c2[k]) for k in c2}
    r['best_nearest_lvlA'] = min(dists, key=dists.get); r['best_parent'] = b['parent']
    r['best_dist_to_parent_deg'] = dists[b['parent']]
    r['best_dist_to_other_min_deg'] = min(v for k, v in dists.items() if k != b['parent'])
    ih_best = ((b['iclass'] * int(d['hdr.nr_dir']) + b['idir']) * int(d['hdr.nr_psi']) + b['ipsi']) * int(d['hdr.nr_trans']) + b['itrans']
    r['best_parent_sig2'] = (ih_best, b['parent'], b['iovertrans']) in sig2set
    r['PASS'] = bool(abs(r['sum_all_over_sumw'] - 1) < 1e-4 and r['sum_sig_over_sumw'] >= frac - 1e-4 and
                     r['parents_equal_sig2'] and r['all_have_nchild'] and r['prior_D_maxdev'] is not None and
                     r['prior_D_maxdev'] < 0.05 and bad == 0 and len(geo) == nro3 and r['best_parent_sig2'] and
                     (r['prior2_dev'] is None or (r['prior2_dev'] < 0.05 and r['prior3_dev'] < 0.05 and r['prior_missing'] == 0)))
    return r

if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('dir'); ap.add_argument('--fraction', type=float, default=0.999)
    ap.add_argument('--json'); a = ap.parse_args()
    res = [check(f, a.fraction) for f in sorted(glob.glob(a.dir + '/d4p3_it*.txt'))]
    cols = ['iter', 'part_id', 'n_sig2', 'parent_orients', 'n_leaves', 'sum_all_over_sumw', 'sum_sig_over_sumw',
            'parents_equal_sig2', 'all_have_nchild', 'prior_D_maxdev', 'geo_n', 'cell_children_misassigned', 'enum_max_deg', 'best_parent',
            'best_nearest_lvlA', 'best_dist_to_parent_deg', 'best_dist_to_other_min_deg', 'best_parent_sig2',
            'pmax2', 'pmax3', 'best2_parent_mass2', 'best2_parent_mass3', 'prior_mode', 'prior_logrange', 'prior2_dev', 'prior2_n',
            'prior3_dev', 'prior3_n', 'PASS']
    print('| ' + ' | '.join(cols) + ' |'); print('|' + '---|' * len(cols))
    for r in res:
        print('| ' + ' | '.join(f'{r[c]:.6g}' if isinstance(r[c], float) else str(r[c]) for c in cols) + ' |')
    print(f'{sum(r["PASS"] for r in res)}/{len(res)} particles PASS')
    if a.json: json.dump(res, open(a.json, 'w'), indent=1)
    sys.exit(0 if res and all(r['PASS'] for r in res) else 1)
