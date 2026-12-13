#!/usr/bin/env python3
"""
jumpers.py -- offline per-update jumper / pose-noise analysis of the D4 strategy runs.

For every run listed in runs/D4/reports/{bg,ha,rib}/compare.json (which includes the
global-only arms GO, GOF and, on HA/RIB, native-trunk3), and every update k >= 2
that has a run_itNNN_data.star (ref = k-1), it measures, per particle (matched by
rlnImageName):

  d_k      symmetry-aware angular distance (degrees) between the pose at k-1 and at k
  J30_k    fraction of particles with d_k >  30 deg
  J10_k    fraction of particles with d_k >  10 deg
  d_med_k  median d_k
  W30_k    fraction of particles whose pose at k is > 30 deg from the same particle's
           pose in the specimen's native reference FINAL iteration
  W10_k    same at > 10 deg
  pmax_k   median rlnMaxValueProbDistribution
  nsig_k   median rlnNrOfSignificantSamples

Angular distance is the geodesic angle of E1^T (L E2 R), minimised over the point-group
operators, i.e. tools/euler_sym.angular_distance_geodesic_array (same convention as
tools/compare_runs.py and the RELION symmetry handling).

Inputs are read-only. Everything is written under runs/D4/jumpers/:
  <sp>/<label>.csv          per-update table
  <sp>/summary.md           per-run summary + correlations
  <sp>/<plot>.svg           four plots per specimen

Usage:
  python3 runs/D4/jumpers/jumpers.py --sp bg
  python3 runs/D4/jumpers/jumpers.py --sp ha
  python3 runs/D4/jumpers/jumpers.py --sp rib
  python3 runs/D4/jumpers/jumpers.py --sp all
"""

import argparse
import json
import math
import os
import re
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
TESTBED = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
sys.path.insert(0, os.path.join(TESTBED, 'tools'))

from starfile_np import read_star                      # noqa: E402
import euler_sym                                       # noqa: E402

RUNS_ROOT = os.path.join(TESTBED, 'runs', 'D4')
REPORTS = os.path.join(RUNS_ROOT, 'reports')
OUTROOT = os.path.join(RUNS_ROOT, 'jumpers')

SPECIMENS = {
    'bg': dict(sym='D2', name='BG', desc='beta-galactosidase, FIX-BG-L3'),
    'ha': dict(sym='C3', name='HA', desc='haemagglutinin 50k, FIX-HA-50K'),
    'rib': dict(sym='C1', name='RIB', desc='ribosome 30k, FIX-RIB-30K'),
}

J_HI = 30.0
J_LO = 10.0


# --------------------------------------------------------------------------- #
# run table (label -> path) from the compare driver, the only label+path source
# --------------------------------------------------------------------------- #
def run_table(spec):
    """[(label, relpath)] in compare.md order, from reports/_make_compare.sh.

    The driver file is the only place that pairs a compare.md label with a run path; it can
    gain arms that a not-yet-rerun compare.md does not have, so the list is intersected with
    the labels of compare.json (i.e. exactly the runs compare.md reports).
    """
    txt = open(os.path.join(REPORTS, '_make_compare.sh')).read()
    m = re.search(r'^%s="(.*)"\s*$' % spec.upper(), txt, re.M)
    if not m:
        raise SystemExit('no %s list in _make_compare.sh' % spec)
    known = [r['run'] for r in json.load(open(os.path.join(REPORTS, spec, 'compare.json')))]
    pairs = [tok.split('=', 1) for tok in m.group(1).split()]
    out = [(lbl, rel) for lbl, rel in pairs if lbl in known]
    extra = [lbl for lbl, _ in pairs if lbl not in known]
    if extra:
        print('[%s] skipped (in _make_compare.sh, not in compare.md): %s'
              % (spec, ', '.join(extra)))
    missing = [l for l in known if l not in dict(pairs)]
    if missing:
        raise SystemExit('[%s] compare.md labels without a path: %s' % (spec, missing))
    return out


def rundir(rel):
    p = os.path.join(RUNS_ROOT, rel)
    r = os.path.join(p, 'run')
    return r if os.path.isdir(r) else p


def table_json(spec, rel):
    return os.path.join(REPORTS, spec, 'tables', rel.replace('/', '_') + '.json')


def compare_json(spec):
    d = json.load(open(os.path.join(REPORTS, spec, 'compare.json')))
    return {r['run']: r for r in d}


def sym_of(rd, fallback):
    """--sym from the command line recorded in any run_itNNN_optimiser.star of the run.

    Fork iterations carry only '--continue ...', but the symlinked prefix iterations
    point at the origin's optimiser.star, whose header line has the full command line.
    """
    for fn in sorted(os.listdir(rd)):
        if not re.match(r'run_it\d+_optimiser\.star$', fn):
            continue
        try:
            with open(os.path.join(rd, fn), errors='replace') as fh:
                head = fh.readline() + fh.readline()
        except OSError:
            continue
        m = re.search(r'--sym\s+(\S+)', head)
        if m:
            return m.group(1)
    return fallback


# --------------------------------------------------------------------------- #
# STAR access
# --------------------------------------------------------------------------- #
def data_iters(rd):
    its = [int(m.group(1)) for m in
           (re.match(r'run_it(\d+)_data\.star$', f) for f in os.listdir(rd)) if m]
    return sorted(its)


def load_poses(path):
    L = read_star(path).block('data_particles').loops[0]
    names = np.asarray(L['rlnImageName']).astype(str)
    poses = np.stack([np.asarray(L['rlnAngleRot'], dtype=np.float64),
                      np.asarray(L['rlnAngleTilt'], dtype=np.float64),
                      np.asarray(L['rlnAnglePsi'], dtype=np.float64)], axis=1)
    # it000 is the input STAR and may carry no confidence columns at all
    pmax = (np.asarray(L['rlnMaxValueProbDistribution'], dtype=np.float64)
            if 'rlnMaxValueProbDistribution' in L else np.full(len(names), np.nan))
    nsig = (np.asarray(L['rlnNrOfSignificantSamples'], dtype=np.float64)
            if 'rlnNrOfSignificantSamples' in L else np.full(len(names), np.nan))
    return names, poses, pmax, nsig


def match(names_a, names_b):
    """Row indices of the intersection, aligned: (ia, ib) with names_a[ia] == names_b[ib]."""
    if len(names_a) == len(names_b) and np.array_equal(names_a, names_b):
        idx = np.arange(len(names_a))
        return idx, idx
    pos = {n: i for i, n in enumerate(names_b)}
    ia = np.array([i for i, n in enumerate(names_a) if n in pos], dtype=np.int64)
    ib = np.array([pos[names_a[i]] for i in ia], dtype=np.int64)
    return ia, ib


def dist(pa, pb, ops):
    return euler_sym.angular_distance_geodesic_array(pa, pb, ops)


# --------------------------------------------------------------------------- #
# per-run analysis
# --------------------------------------------------------------------------- #
def analyse_run(spec, label, rel, ops, ref):
    """Return (rows, info) where rows is the per-update list of dicts."""
    rd = rundir(rel)
    its = data_iters(rd)
    tj = table_json(spec, rel)
    meta = {}
    if os.path.exists(tj):
        for r in json.load(open(tj)):
            if r.get('iter') == 'final':
                continue
            meta[int(r['iter'])] = r
    # last global update g: last iteration with local == 'no' strictly before the first
    # local iteration; runs that never go local use their final iteration.
    seq = [(it, meta.get(it, {}).get('local', 'no')) for it in its]
    first_local = next((i for i, (it, lo) in enumerate(seq) if lo == 'yes'), None)
    if first_local is None:
        g = its[-1]
    else:
        g = seq[first_local - 1][0] if first_local > 0 else its[0]
    final = its[-1]

    rows = []
    snap = {}
    prev = None
    ref_names = ref[0]
    for it in its:
        names, poses, pmax, nsig = load_poses(os.path.join(rd, 'run_it%03d_data.star' % it))
        if it in (g, final):
            snap[it] = (names, poses)
        if it >= 2 and prev is not None:
            ia, ib = match(prev[0], names)
            # W: distance to the native reference FINAL pose, per particle of this iteration
            pos = {n: i for i, n in enumerate(ref_names)}
            keep = np.array([i for i, n in enumerate(names) if n in pos], dtype=np.int64)
            rj = np.array([pos[names[i]] for i in keep], dtype=np.int64)
            w = np.full(len(names), np.nan)
            if len(keep):
                w[keep] = dist(poses[keep], ref[1][rj], ops)
            # d: distance to this particle's pose in the previous iteration
            dd = np.full(len(names), np.nan)
            if len(ia):
                dd[ia] = dist(prev[1][ib], poses[ia], ops)
            ok = ~np.isnan(dd)
            okw = ~np.isnan(w)
            m = meta.get(it, {})
            rows.append(dict(
                iter=it,
                src=src_of(rd, it),
                local=m.get('local', ''),
                order=m.get('hp', ''),
                res_A=m.get('res_A', None),
                n=int(ok.sum()),
                stage=m.get('stage', ''),
                d_median=float(np.median(dd[ok])) if ok.any() else float('nan'),
                d_p75=float(np.percentile(dd[ok], 75)) if ok.any() else float('nan'),
                J30=float(np.mean(dd[ok] > J_HI)) if ok.any() else float('nan'),
                J10=float(np.mean(dd[ok] > J_LO)) if ok.any() else float('nan'),
                W30=float(np.mean(w[okw] > J_HI)) if okw.any() else float('nan'),
                W10=float(np.mean(w[okw] > J_LO)) if okw.any() else float('nan'),
                pmax_median=float(np.median(pmax)),
                nsig_median=float(np.median(nsig)),
                _d=dd, _w=w,
            ))
        prev = (names, poses)

    # split of the W30 set at g
    info = dict(label=label, rel=rel, iters=its, g=g, final=final,
                res_g=None, pmax_g=None, nsig_g=None, J30_g=None, J10_g=None,
                W30_g=None, W10_g=None, n_W30_g=0, n_still_jumping=0,
                n_stable_wrong=0, n_other=0, still_jumping=float('nan'),
                stable_wrong=float('nan'), other=float('nan'),
                final_W30=float('nan'), final_W10=float('nan'),
                end_W10_from_g_W30=float('nan'), n=0, n_end10=0)
    row = next((r for r in rows if r['iter'] == g), None)
    if row is not None:
        info.update(res_g=row['res_A'], pmax_g=row['pmax_median'], nsig_g=row['nsig_median'],
                    J30_g=row['J30'], J10_g=row['J10'], W30_g=row['W30'],
                    W10_g=row['W10'], n=row['n'])
        w = row['_w']
        dd = row['_d']
        ok = ~np.isnan(w)
        wrong = ok & (w > J_HI)
        info['n_W30_g'] = int(wrong.sum())
        if wrong.any():
            jumping = wrong & (dd > J_HI)
            stable = wrong & (dd <= J_LO)
            other = wrong & (dd > J_LO) & (dd <= J_HI)
            nw = float(wrong.sum())
            info['n_still_jumping'] = int(jumping.sum())
            info['n_stable_wrong'] = int(stable.sum())
            info['n_other'] = int(other.sum())
            info['still_jumping'] = float(jumping.sum() / nw)
            info['stable_wrong'] = float(stable.sum() / nw)
            info['other'] = float(other.sum() / nw)
    frow = next((r for r in rows if r['iter'] == final), None)
    if frow is not None:
        info['final_W30'] = frow['W30']
        info['final_W10'] = frow['W10']
        info['n_end10'] = int(np.nansum(frow['_w'] > J_LO))
    # of the particles > 10 deg from native at the END, which were already > 30 deg at g?
    if g in snap or final in snap:
        pos_ref = {n: i for i, n in enumerate(ref_names)}

        def wvec(names, poses):
            keep = np.array([i for i, n in enumerate(names) if n in pos_ref], dtype=np.int64)
            rj = np.array([pos_ref[names[i]] for i in keep], dtype=np.int64)
            w = np.full(len(names), np.nan)
            if len(keep):
                w[keep] = dist(poses[keep], ref[1][rj], ops)
            return w

        ng, pg_ = snap[g]
        nf, pf_ = snap[final]
        wg = wvec(ng, pg_) if final != g else wvec(nf, pf_)
        wf = wvec(nf, pf_)
        info['n_end10'] = int(np.nansum(wf > J_LO))
        if final == g:
            if info['n_end10']:
                info['end_W10_from_g_W30'] = float(np.nansum(wg > J_HI) / info['n_end10'])
        else:
            pos_g = {n: i for i, n in enumerate(ng)}
            keep = np.array([i for i, n in enumerate(nf) if nf[i] in pos_g], dtype=np.int64)
            if len(keep):
                jg = np.array([pos_g[nf[i]] for i in keep], dtype=np.int64)
                sel = wf[keep] > J_LO
                info['n_end10'] = int(sel.sum())
                if sel.any():
                    info['end_W10_from_g_W30'] = float(np.mean(wg[jg][sel] > J_HI))
    # keep per-particle arrays out of the CSV rows
    for r in rows:
        r.pop('_d', None)
        r.pop('_w', None)
    return rows, info


def src_of(rd, it):
    """'prefix:<origin>' for a symlinked prefix iteration, 'ckpt'/'own' otherwise."""
    p = os.path.join(rd, 'run_it%03d_optimiser.star' % it)
    if os.path.islink(p):
        o = os.path.dirname(os.path.realpath(p))
        return 'prefix:' + os.path.basename(o[:-4] if o.endswith('/run') else o)
    regs = [i for i in data_iters(rd)
            if not os.path.islink(os.path.join(rd, 'run_it%03d_optimiser.star' % i))]
    if it == regs[0] and len(regs) < len(data_iters(rd)):
        return 'ckpt'
    return 'own' if it > 0 else 'init'


# --------------------------------------------------------------------------- #
# SVG (matplotlib-free), same look as tools/refine_report.py's svg_plot
# --------------------------------------------------------------------------- #
PALETTE = ['#1f77b4', '#d62728', '#2ca02c', '#ff7f0e', '#9467bd',
           '#8c564b', '#e377c2', '#17becf', '#7f7f7f', '#bcbd22',
           '#aec7e8', '#ff9896', '#98df8a', '#ffbb78', '#c5b0d5',
           '#c49c94', '#f7b6d2', '#9edae5', '#bbbbbb', '#dbdb8d']


def esc(t):
    return str(t).replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')


def fmt_tick(v, nd):
    if v == 0:
        return '0'
    if abs(v) >= 1000:
        return '%.0f' % v
    s = ('%.' + str(nd) + 'g') % v
    return s


def nice_ticks(lo, hi, n=6):
    if not np.isfinite(lo) or not np.isfinite(hi):
        return [0.0, 1.0]
    if hi <= lo:
        hi = lo + 1.0
    raw = (hi - lo) / max(1, n)
    mag = 10 ** math.floor(math.log10(raw)) if raw > 0 else 1.0
    for mult in (1, 2, 2.5, 5, 10):
        step = mult * mag
        if (hi - lo) / step <= n:
            break
    start = math.floor(lo / step) * step
    ticks = []
    v = start
    while v <= hi + step * 0.5:
        ticks.append(v)
        v += step
    return ticks


def xy_plot(curves, out, title, xlabel, ylabel, ymin=None, ymax=None,
            xmin=None, xmax=None, xreverse=False, ypercent=True,
            xlabel_top=None):
    """curves = [(label, xs, ys)]; draws polylines with a legend on the right."""
    curves = [(lab, np.asarray(xs, float), np.asarray(ys, float)) for lab, xs, ys in curves]
    curves = [(lab, xs, ys) for lab, xs, ys in curves if len(xs)]
    n = len(curves)
    W, L, R, T, B = 1000, 84, 300, 64, 74
    pw = W - L - R
    ph = 470
    per = 17
    rows_max = max(1, int((ph - 10) // per))
    ncol = max(1, math.ceil(n / rows_max))
    H = T + ph + B
    if ncol > 1:
        W = W + 190 * (ncol - 1)
        pw = W - L - R

    allx = np.concatenate([c[1][np.isfinite(c[1])] for c in curves])
    ally = np.concatenate([c[2][np.isfinite(c[2])] for c in curves])
    x0 = xmin if xmin is not None else float(allx.min())
    x1 = xmax if xmax is not None else float(allx.max())
    if x1 <= x0:
        x1 = x0 + 1.0
    y0 = ymin if ymin is not None else 0.0
    y1 = ymax if ymax is not None else float(ally.max()) * 1.08
    if y1 <= y0:
        y1 = y0 + 1.0

    def X(x):
        s = (x - x0) / (x1 - x0)
        if xreverse:
            s = 1.0 - s
        return L + pw * s

    def Y(y):
        return T + ph * (y1 - y) / (y1 - y0)

    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
         'viewBox="0 0 %d %d" font-family="Helvetica,Arial,sans-serif" font-size="12">'
         % (W, H, W, H),
         '<rect width="%d" height="%d" fill="white"/>' % (W, H),
         '<text x="%d" y="26" font-size="15" font-weight="bold">%s</text>' % (L, esc(title))]
    if xlabel_top:
        o.append('<text x="%d" y="%d" text-anchor="middle" font-size="11" fill="#666">%s</text>'
                 % (L + pw / 2, T - 30, esc(xlabel_top)))

    yt = nice_ticks(y0, y1, 5)
    for v in yt:
        if v < y0 - 1e-12 or v > y1 + 1e-12:
            continue
        yy = Y(v)
        o.append('<line x1="%d" x2="%d" y1="%.1f" y2="%.1f" stroke="#eee"/>' % (L, L + pw, yy, yy))
        lab = ('%.1f%%' % (100 * v)) if ypercent else fmt_tick(v, 3)
        o.append('<text x="%d" y="%.1f" text-anchor="end">%s</text>' % (L - 8, yy + 4, lab))
    xt = nice_ticks(x0, x1, 6)
    for v in xt:
        if v < x0 - 1e-12 or v > x1 + 1e-12:
            continue
        xx = X(v)
        o.append('<line x1="%.1f" x2="%.1f" y1="%d" y2="%d" stroke="#f3f3f3"/>'
                 % (xx, xx, T, T + ph))
        o.append('<text x="%.1f" y="%d" text-anchor="middle">%s</text>'
                 % (xx, T + ph + 18, fmt_tick(v, 3)))
    o.append('<rect x="%d" y="%d" width="%d" height="%d" fill="none" stroke="#333"/>'
             % (L, T, pw, ph))
    o.append('<text x="%d" y="%d" text-anchor="middle">%s</text>'
             % (L + pw / 2, T + ph + 44, esc(xlabel)))
    o.append('<text x="20" y="%d" text-anchor="middle" transform="rotate(-90 20 %d)">%s</text>'
             % (T + ph / 2, T + ph / 2, esc(ylabel)))

    for k, (lab, xs, ys) in enumerate(curves):
        c = PALETTE[k % len(PALETTE)]
        dash = '' if k < len(PALETTE) else ' stroke-dasharray="6,3"'
        ok = np.isfinite(xs) & np.isfinite(ys)
        pts = ' '.join('%.1f,%.1f' % (X(x), Y(min(y1, max(y0, y))))
                       for x, y in zip(xs[ok], ys[ok]))
        o.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="1.5"%s/>'
                 % (pts, c, dash))
        o.append('<circle cx="%.1f" cy="%.1f" r="1.9" fill="%s"/>'
                 % (X(xs[ok][-1]), Y(min(y1, max(y0, ys[ok][-1]))), c))
        col, row = divmod(k, rows_max)
        lx = L + pw + 16 + col * 190
        ly = T + 10 + per * row
        o.append('<line x1="%.1f" x2="%.1f" y1="%.1f" y2="%.1f" stroke="%s" stroke-width="2.5"%s/>'
                 % (lx, lx + 22, ly, ly, c, dash))
        o.append('<text x="%.1f" y="%.1f">%s</text>' % (lx + 28, ly + 4, esc(lab)))
    o.append('</svg>')
    with open(out, 'w') as fh:
        fh.write('\n'.join(o) + '\n')


# --------------------------------------------------------------------------- #
# statistics
# --------------------------------------------------------------------------- #
def rankdata(x):
    x = np.asarray(x, float)
    order = np.argsort(x, kind='mergesort')
    ranks = np.empty(len(x), float)
    sx = x[order]
    i = 0
    while i < len(x):
        j = i
        while j + 1 < len(x) and sx[j + 1] == sx[i]:
            j += 1
        ranks[order[i:j + 1]] = 0.5 * (i + j) + 1.0
        i = j + 1
    return ranks


def pearson(a, b):
    a = a - a.mean()
    b = b - b.mean()
    den = math.sqrt(float((a * a).sum()) * float((b * b).sum()))
    return float((a * b).sum() / den) if den > 0 else float('nan')


def spearman(x, y, nperm=20000, seed=0):
    x = np.asarray(x, float)
    y = np.asarray(y, float)
    ok = np.isfinite(x) & np.isfinite(y)
    x, y = x[ok], y[ok]
    n = len(x)
    if n < 4:
        return float('nan'), n, float('nan')
    rx, ry = rankdata(x), rankdata(y)
    rho = pearson(rx, ry)
    if not np.isfinite(rho):
        return rho, n, float('nan')
    rng = np.random.default_rng(seed)
    ry0 = ry - ry.mean()
    den = math.sqrt(float((ry0 * ry0).sum()))
    count = 0
    for _ in range(nperm):
        p = rng.permutation(ry)
        p0 = p - p.mean()
        d = math.sqrt(float((p0 * p0).sum())) * math.sqrt(float(((rx - rx.mean()) ** 2).sum()))
        r = float(((rx - rx.mean()) * p0).sum()) / d if d > 0 else 0.0
        if abs(r) >= abs(rho):
            count += 1
    return rho, n, (count + 1) / (nperm + 1)


# --------------------------------------------------------------------------- #
# driver
# --------------------------------------------------------------------------- #
def write_csv(path, rows):
    cols = ['iter', 'src', 'local', 'stage', 'order', 'res_A', 'n', 'd_median', 'd_p75',
            'J30', 'J10', 'W30', 'W10', 'pmax_median', 'nsig_median']
    with open(path, 'w') as fh:
        fh.write(','.join(cols) + '\n')
        for r in rows:
            vals = []
            for c in cols:
                v = r.get(c, '')
                if isinstance(v, float):
                    vals.append('' if not np.isfinite(v) else ('%.6g' % v))
                elif isinstance(v, (int, np.integer)):
                    vals.append(str(int(v)))
                else:
                    vals.append('' if v is None else str(v))
            fh.write(','.join(vals) + '\n')


def pct(v, nd=1):
    if v is None or not np.isfinite(v):
        return '—'
    return ('%.' + str(nd) + 'f%%') % (100 * v)


def num(v, nd=2):
    if v is None or (isinstance(v, float) and not np.isfinite(v)):
        return '—'
    return ('%.' + str(nd) + 'f') % v


def do_specimen(spec):
    cfg = SPECIMENS[spec]
    outdir = os.path.join(OUTROOT, spec)
    os.makedirs(outdir, exist_ok=True)
    ops = euler_sym.symmetry_operators(cfg['sym'])
    runs = run_table(spec)
    cmpj = compare_json(spec)
    ref_label = next((l for l, _ in runs if re.match(r'^(native[-_ ]?cont|cont)', l)), 'native-cnf1')
    ref_rel = dict(runs)[ref_label]
    rrd = rundir(ref_rel)
    ref_final_it = data_iters(rrd)[-1]
    ref = load_poses(os.path.join(rrd, 'run_it%03d_data.star' % ref_final_it))
    print('[%s] reference = %s (%s it%03d), sym=%s ops=%d, N=%d'
          % (spec, ref_label, ref_rel, ref_final_it, cfg['sym'], len(ops), len(ref[0])))

    infos = []
    skipped = []
    for label, rel in runs:
        rd = rundir(rel)
        if not os.path.isdir(rd) or not data_iters(rd):
            skipped.append((label, rel, 'no run directory or no run_itNNN_data.star'))
            print('  ! skipped %s (%s): %s' % (label, rel, skipped[-1][2]))
            continue
        sym = sym_of(rd, cfg['sym'])
        if sym.upper() != cfg['sym']:
            print('  ! %s: --sym %s != specimen %s' % (label, sym, cfg['sym']))
        try:
            rows, info = analyse_run(spec, label, rel, ops, ref)
        except Exception as exc:                                  # keep going per run
            skipped.append((label, rel, '%s: %s' % (type(exc).__name__, exc)))
            print('  ! skipped %s (%s): %s' % (label, rel, skipped[-1][2]))
            continue
        write_csv(os.path.join(outdir, label + '.csv'), rows)
        d05 = cmpj.get(label, {}).get('d05_A')
        info['d05'] = d05
        info['sym'] = sym
        infos.append(info)
        print('  %-14s its=%d..%d g=%d final=%d J30_g=%s W30_g=%s W10_fin=%s d05=%s'
              % (label, info['iters'][0], info['iters'][-1], info['g'], info['final'],
                 pct(info['J30_g']), pct(info['W30_g']), pct(info['final_W10']),
                 '' if d05 is None else '%+.4f' % d05))

    write_summary(spec, cfg, infos, ref_label, ref_rel, ref_final_it, outdir, skipped)
    write_plots(spec, cfg, infos, outdir)
    return infos, skipped


def write_summary(spec, cfg, infos, ref_label, ref_rel, ref_final_it, outdir, skipped=()):
    L = []
    L.append('# D4 jumpers — %s (%s; %s, N = %d)\n' % (cfg['name'], cfg['desc'], cfg['sym'],
                                                     max([i['n'] for i in infos] or [0])))
    L.append('Offline analysis of the saved per-iteration STARs; no refinement, no GPU. '
             'Script: `runs/D4/jumpers/jumpers.py`.\n')
    L.append('* **d_k** — symmetry-aware angular distance (geodesic angle of '
             '`E1^T (L E2 R)`, min over the %s operators) between a particle\'s pose in '
             'iteration k-1 and k; particles matched by `rlnImageName`.' % cfg['sym'])
    L.append('* **J30 / J10** — fraction of particles with d_k > 30° / > 10°; **d_med** — median d_k.')
    L.append('* **W30 / W10** — fraction of particles > 30° / > 10° from the same particle\'s pose '
             'in the native reference FINAL iteration (`%s`, `%s`, it%03d).'
             % (ref_label, ref_rel, ref_final_it))
    L.append('* **g** — last global update (last iteration with `local = no` before local search '
             'starts; runs that never go local use their final iteration).')
    L.append('* **stillJumping / stableWrong** — of the particles > 30° wrong at g (W30 set): '
             'fraction still jumping at g (d_g > 30°) / fraction stable-but-wrong (d_g ≤ 10°).')
    L.append('* **endW10←gW30** — of the particles > 10° from native at the END of the run, '
             'fraction that were already > 30° wrong at g.')
    L.append('* **d05** — the run\'s final Δ0.5 Å from `reports/%s/compare.md`; '
             'W10/W30 final are at the run\'s last iteration.\n' % spec)
    L.append('Prefix iterations of a `--continue` fork are symlinks to the origin run, so their '
             'd_k values are shared with that origin (and with every other fork of it).\n')

    L.append('## Per-run summary\n')
    L.append('| label | g | res_g (Å) | J30_g | J10_g | W30_g | stillJumping_g | stableWrong_g '
             '| pmax_g | nsig_g | final W10 | final W30 | d05 (Å) | endW10←gW30 |')
    L.append('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|')
    for i in infos:
        L.append('| %s | %d | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |'
                 % (i['label'], i['g'], num(i['res_g'], 2), pct(i['J30_g']), pct(i['J10_g']),
                    pct(i['W30_g']), pct(i['still_jumping']), pct(i['stable_wrong']),
                    num(i['pmax_g'], 3), num(i['nsig_g'], 1), pct(i['final_W10']),
                    pct(i['final_W30']),
                    '' if i['d05'] is None else '%+.4f' % i['d05'],
                    pct(i['end_W10_from_g_W30'])))
    L.append('')

    L.append('## W30 set at g — counts\n')
    L.append('| label | g | n | n W30_g | stillJumping | stableWrong | other (10–30°) | '
             'n end>10° | endW10←gW30 |')
    L.append('|---|---|---|---|---|---|---|---|---|')
    for i in infos:
        L.append('| %s | %d | %d | %d | %d (%s) | %d (%s) | %d (%s) | %d | %s |'
                 % (i['label'], i['g'], i['n'], i['n_W30_g'], i['n_still_jumping'],
                    pct(i['still_jumping']), i['n_stable_wrong'], pct(i['stable_wrong']),
                    i['n_other'], pct(i['other']), i['n_end10'],
                    pct(i['end_W10_from_g_W30'])))
    L.append('')

    go = [i for i in infos if i['label'].startswith('GO')]
    if go:
        L.append('## Global-only runs — per-update table (GO, GOF)\n')
        L.append('`GO` and `GOF` never enter local search, so `g` is their final update and '
                 '`W30_g` there is the final W30. `stage` is the ladder stage of that update '
                 'from the run\'s `refine_report.py table` JSON (blank for the it001/it002 '
                 'prefix updates). `it` is the update index k of the reported step (k-1 → k).\n')
        L.append('| label | it | stage | res (Å) | J30 | W30 | pmax | nsig |')
        L.append('|---|---|---|---|---|---|---|---|')
        for i in go:
            for r in csv_full(outdir, i['label']):
                L.append('| %s | %d | %s | %s | %s | %s | %s | %s |'
                         % (i['label'], r['iter'], r['stage'] or '—',
                            num(r['res_A'], 2), pct(r['J30']), pct(r['W30']),
                            num(r['pmax_median'], 3), num(r['nsig_median'], 1)))
        L.append('')
        L.append('W30 and pmax at the first update of each stage:\n')
        L.append('| label | stage | first it | res (Å) | J30 | W30 | pmax | nsig |')
        L.append('|---|---|---|---|---|---|---|---|')
        for i in go:
            seen = {}
            for r in csv_full(outdir, i['label']):
                st = r['stage']
                if st and st not in seen:
                    seen[st] = r
            for st in sorted(seen, key=lambda s: int(s) if str(s).isdigit() else 999):
                r = seen[st]
                L.append('| %s | %s | %d | %s | %s | %s | %s | %s |'
                         % (i['label'], st, r['iter'], num(r['res_A'], 2), pct(r['J30']),
                            pct(r['W30']), num(r['pmax_median'], 3),
                            num(r['nsig_median'], 1)))
        L.append('')

    nat = [i for i in infos if i['label'].startswith(('native', 'N2'))]
    if nat:
        L.append('## Native floor (init / repeats vs `%s`)\n' % ref_label)
        L.append('| label | g | J30_g | W30_g | final W10 | final W30 | d05 (Å) |')
        L.append('|---|---|---|---|---|---|---|')
        for i in nat:
            L.append('| %s | %d | %s | %s | %s | %s | %s |'
                     % (i['label'], i['g'], pct(i['J30_g']), pct(i['W30_g']),
                        pct(i['final_W10']), pct(i['final_W30']),
                        '' if i['d05'] is None else '%+.4f' % i['d05']))
        L.append('')

    L.append('## Spearman correlations across runs (%s, n = number of runs with both values)\n'
             % cfg['name'])
    metrics = ['J30_g', 'W30_g', 'stable_wrong']
    pairs = []
    for m in metrics:
        pairs.append((m, 'd05', [i[m] for i in infos],
                      [np.nan if i['d05'] is None else i['d05'] for i in infos]))
        pairs.append((m, 'final_W10', [i[m] for i in infos],
                      [i['final_W10'] for i in infos]))
    pairs.append(('J30_g', 'W30_g', [i['J30_g'] for i in infos],
                  [i['W30_g'] for i in infos]))
    L.append('| x | y | Spearman rho | n | permutation p (20k) |')
    L.append('|---|---|---|---|---|')
    for a, b, xs, ys in pairs:
        rho, n, p = spearman(xs, ys)
        L.append('| %s | %s | %s | %d | %s |'
                 % (a, b, '' if not np.isfinite(rho) else '%+.3f' % rho, n,
                    '' if not np.isfinite(p) else '%.4f' % p))
    L.append('')
    L.append('Sign of `d05`: positive = worse 0.5 crossing than `%s`.\n' % ref_label)
    L.append('## Plots\n')
    L.append('`j30_vs_update.svg`, `w30_vs_update.svg` (per update, all runs), '
             '`j30_vs_resolution.svg` (global updates only, better resolution to the right), '
             '`pmax_vs_resolution.svg` (all updates). One polyline per run; all runs share the '
             'symlinked prefix iterations, so their early points coincide and overdraw.\n')
    L.append('## Regenerate\n')
    L.append('```bash\ncd /opt/relion-opt-tools/testbed\n'
             'python3 runs/D4/jumpers/jumpers.py --sp %s --check-svg\n```\n' % spec)
    if skipped:
        L.append('## Runs skipped\n')
        L.append('| label | path | reason |')
        L.append('|---|---|---|')
        for lbl, rel, why in skipped:
            L.append('| %s | `%s` | %s |' % (lbl, rel, why))
        L.append('')
    open(os.path.join(outdir, 'summary.md'), 'w').write('\n'.join(L) + '\n')


def write_plots(spec, cfg, infos, outdir):
    # 1. J30 vs update
    cur = [(i['label'],
            [r['iter'] for r in csv_rows(outdir, i['label'])],
            [r['J30'] for r in csv_rows(outdir, i['label'])])
           for i in infos]
    xy_plot(cur, os.path.join(outdir, 'j30_vs_update.svg'),
            'D4 %s — fraction of particles jumping > 30° per update' % cfg['name'],
            'update (iteration)', 'fraction with d > 30°',
            xmin=2, ymax=max([0.05] + [max(r['J30'] for r in csv_rows(outdir, i['label'])
                                       if np.isfinite(r['J30'])) for i in infos]) * 1.1)

    # 3. W30 vs update
    cur = [(i['label'],
            [r['iter'] for r in csv_rows(outdir, i['label'])],
            [r['W30'] for r in csv_rows(outdir, i['label'])])
           for i in infos]
    xy_plot(cur, os.path.join(outdir, 'w30_vs_update.svg'),
            'D4 %s — fraction > 30° from the native final poses, per update' % cfg['name'],
            'update (iteration)', 'fraction > 30° from native final',
            xmin=2, ymax=max([0.05] + [max(r['W30'] for r in csv_rows(outdir, i['label'])
                                       if np.isfinite(r['W30'])) for i in infos]) * 1.1)

    # 2. J30 vs current resolution, global updates only
    cur = []
    for i in infos:
        rs = [r for r in csv_rows(outdir, i['label'])
              if r['local'] == 'no' and np.isfinite(r['res_A']) and np.isfinite(r['J30'])]
        cur.append((i['label'], [r['res_A'] for r in rs], [r['J30'] for r in rs]))
    xy_plot(cur, os.path.join(outdir, 'j30_vs_resolution.svg'),
            'D4 %s — jumpers vs current resolution (global updates only)' % cfg['name'],
            'current resolution (Å) — better resolution to the right',
            'fraction with d > 30°',
            xreverse=True, ypercent=True)

    # 4. pmax vs current resolution, all updates
    cur = []
    for i in infos:
        rs = [r for r in csv_rows(outdir, i['label'])
              if np.isfinite(r['res_A']) and np.isfinite(r['pmax_median'])]
        cur.append((i['label'], [r['res_A'] for r in rs], [r['pmax_median'] for r in rs]))
    xy_plot(cur, os.path.join(outdir, 'pmax_vs_resolution.svg'),
            'D4 %s — median rlnMaxValueProbDistribution vs current resolution' % cfg['name'],
            'current resolution (Å) — better resolution to the right',
            'median pmax', xreverse=True, ypercent=False, ymin=0.0, ymax=1.05)


_CSV_CACHE = {}


def csv_full(outdir, label):
    """Every column of <label>.csv, typed; 'stage' for the per-stage report."""
    rows = []
    with open(os.path.join(outdir, label + '.csv')) as fh:
        hdr = fh.readline().strip().split(',')
        for line in fh:
            d = dict(zip(hdr, line.rstrip('\n').split(',')))
            num_or_nan = lambda k: float(d[k]) if d.get(k) else float('nan')   # noqa: E731
            rows.append(dict(iter=int(d['iter']), stage=d.get('stage', ''),
                             local=d.get('local', ''),
                             res_A=num_or_nan('res_A'),
                             J30=num_or_nan('J30'), W30=num_or_nan('W30'),
                             pmax_median=num_or_nan('pmax_median'),
                             nsig_median=num_or_nan('nsig_median')))
    return rows


def csv_rows(outdir, label):
    key = (outdir, label)
    if key in _CSV_CACHE:
        return _CSV_CACHE[key]
    rows = []
    with open(os.path.join(outdir, label + '.csv')) as fh:
        hdr = fh.readline().strip().split(',')
        for line in fh:
            v = line.rstrip('\n').split(',')
            d = dict(zip(hdr, v))
            out = {'iter': int(d['iter']), 'local': d['local'],
                   'res_A': float(d['res_A']) if d['res_A'] else float('nan'),
                   'J30': float(d['J30']) if d['J30'] else float('nan'),
                   'W30': float(d['W30']) if d['W30'] else float('nan'),
                   'pmax_median': float(d['pmax_median']) if d['pmax_median'] else float('nan')}
            rows.append(out)
    _CSV_CACHE[key] = rows
    return rows


def check_svg(path):
    import xml.etree.ElementTree as ET
    t = ET.parse(path)
    root = t.getroot()
    pl = root.findall('.//{http://www.w3.org/2000/svg}polyline')
    pts = sum(len(p.get('points').split()) for p in pl)
    return len(pl), pts


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--sp', default='all', choices=['bg', 'ha', 'rib', 'all'])
    ap.add_argument('--check-svg', action='store_true')
    a = ap.parse_args()
    specs = ['bg', 'ha', 'rib'] if a.sp == 'all' else [a.sp]
    for sp in specs:
        do_specimen(sp)
    if a.check_svg:
        for sp in specs:
            for f in sorted(os.listdir(os.path.join(OUTROOT, sp))):
                if f.endswith('.svg'):
                    n, pts = check_svg(os.path.join(OUTROOT, sp, f))
                    print('  svg ok %s/%s: %d polylines, %d points' % (sp, f, n, pts))


if __name__ == '__main__':
    main()
