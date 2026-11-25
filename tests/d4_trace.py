#!/usr/bin/env python3
"""D4 step 1 (offline part): joined particle x update trace from a run's saved per-iteration STARs.

Per particle (stable ID = image name) and update t (it01..): half-set, optics group, defocus, view bin, pose, shift,
symmetry-aware angular displacement vs t-1 (radians, RELION's calculateAngularDistance), shift change (A), pmax,
number of significant samples, log-likelihood contribution, and the edge-displacement ratio
r_i(t) = (D/2) * dtheta_i(t) / d(t).
Per update: HEALPix order, coarse angular step (rad), effective alignment resolution d(t) = 2 * apix * box / current_size
(source: rlnCurrentImageSize of the update's model.star, i.e. the active Fourier support used for alignment),
gold-standard model resolution (rlnCurrentResolution), and the scale indicator q(t) = (D/2) * step / d(t).
q and r are scale indicators, not cutoffs (D4).
NOT available from STARs (needs the instrumented diagnostic run): posterior mass by common parent, competing modes,
within-mode spread.
Usage: d4_trace.py RUN_DIR OUT_PREFIX --sym D2 --diameter 200 [--apix A]
"""
import argparse, glob, json, re, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).parent))
from d2s4_shadow import euler, sym_ops, ang_dist  # noqa: E402


def read_particles(path):
    txt = open(path).read()
    blk = txt[txt.index('data_particles'):]
    lines = blk.splitlines()
    cols = [l.split()[0] for l in lines if l.startswith('_rln')]
    rows = [l.split() for l in lines if l.strip() and not l.startswith(('_', 'loop_', 'data_', '#'))]
    rows = [r for r in rows if len(r) == len(cols)]
    ix = {c: i for i, c in enumerate(cols)}
    out = {'name': np.array([r[ix['_rlnImageName']] for r in rows])}
    for c in ('AngleRot', 'AngleTilt', 'AnglePsi', 'OriginXAngst', 'OriginYAngst', 'MaxValueProbDistribution',
              'NrOfSignificantSamples', 'LogLikeliContribution', 'RandomSubset', 'OpticsGroup', 'DefocusU', 'DefocusV'):
        k = '_rln' + c
        out[c] = np.array([float(r[ix[k]]) for r in rows]) if k in ix else np.full(len(rows), np.nan)
    o = np.argsort(out['name'])
    return {k: v[o] for k, v in out.items()}


def star_val(path, label):
    m = re.search(r'^_%s\s+(\S+)' % label, open(path).read(), re.M)
    return float(m.group(1)) if m else float('nan')


def view_bin(tilt, rot):
    """48 equal-area direction bins: 6 bands in cos(tilt) x 8 sectors in rot."""
    band = np.clip(((np.cos(np.radians(tilt)) + 1) / 2 * 6).astype(int), 0, 5)
    sect = (np.mod(rot, 360.) / 45.).astype(int) % 8
    return band * 8 + sect


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('run_dir'); ap.add_argument('out_prefix')
    ap.add_argument('--sym', required=True); ap.add_argument('--diameter', type=float, required=True)
    a = ap.parse_args()
    R = Path(a.run_dir); ops = sym_ops(a.sym)
    its = sorted(int(re.search(r'it(\d+)', f).group(1)) for f in glob.glob(str(R / 'run_it0*_data.star')))
    its = [i for i in its if i >= 1]
    P = {t: read_particles(R / f'run_it{t:03d}_data.star') for t in its}
    names = P[its[0]]['name']
    for t in its: assert (P[t]['name'] == names).all()
    N, U = len(names), len(its)
    # optics: pixel size and box from the data.star optics block
    txt = open(R / f'run_it{its[0]:03d}_data.star').read()
    ob = txt[txt.index('data_optics'):txt.index('data_particles')]
    ocols = [l.split()[0] for l in ob.splitlines() if l.startswith('_rln')]
    orow = [l.split() for l in ob.splitlines() if l.strip() and not l.startswith(('_', 'loop_', 'data_', '#'))][0]
    apix = float(orow[ocols.index('_rlnImagePixelSize')]); box = int(float(orow[ocols.index('_rlnImageSize')]))
    per = []
    arr = {k: np.full((U, N), np.nan, dtype=np.float32) for k in
           ('dtheta_rad', 'dshift_A', 'edge_ratio', 'pmax', 'nsig', 'loglik', 'rot', 'tilt', 'psi', 'x', 'y', 'view')}
    for j, t in enumerate(its):
        p = P[t]
        order = int(star_val(R / f'run_it{t:03d}_sampling.star', 'rlnHealpixOrder'))
        step = np.radians(360. / (6 * 2 ** order))
        cs = star_val(R / f'run_it{t:03d}_half1_model.star', 'rlnCurrentImageSize')
        dres = 2 * apix * box / cs if cs > 0 else float('nan')
        mres = star_val(R / f'run_it{t:03d}_half1_model.star', 'rlnCurrentResolution'); mres = 1. / mres if mres < 1 else mres  # stored as 1/A
        arr['pmax'][j] = p['MaxValueProbDistribution']; arr['nsig'][j] = p['NrOfSignificantSamples']
        arr['loglik'][j] = p['LogLikeliContribution']
        arr['rot'][j], arr['tilt'][j], arr['psi'][j] = p['AngleRot'], p['AngleTilt'], p['AnglePsi']
        arr['x'][j], arr['y'][j] = p['OriginXAngst'], p['OriginYAngst']
        arr['view'][j] = view_bin(p['AngleTilt'], p['AngleRot'])
        row = {'iter': t, 'order': order, 'step_rad': step, 'current_size': cs, 'd_align_A': dres, 'd_model_A': mres,
               'q': (a.diameter / 2) * step / dres if dres == dres else None}
        if j > 0 and its[j - 1] == t - 1:
            q = P[t - 1]
            dth = np.radians(ang_dist(euler(p['AngleRot'], p['AngleTilt'], p['AnglePsi']),
                                      euler(q['AngleRot'], q['AngleTilt'], q['AnglePsi']), ops))
            dsh = np.hypot(p['OriginXAngst'] - q['OriginXAngst'], p['OriginYAngst'] - q['OriginYAngst'])
            er = (a.diameter / 2) * dth / dres
            arr['dtheta_rad'][j], arr['dshift_A'][j], arr['edge_ratio'][j] = dth, dsh, er
            vb = arr['view'][j].astype(int)
            frac_by_view = np.array([np.mean(er[vb == v] > 1) if np.any(vb == v) else np.nan for v in range(48)])
            row.update({
                'dtheta_deg_mean': float(np.degrees(dth.mean())), 'dtheta_deg_median': float(np.degrees(np.median(dth))),
                'dtheta_deg_p90': float(np.degrees(np.percentile(dth, 90))),
                'dshift_A_median': float(np.median(dsh)),
                'edge_ratio_median': float(np.median(er)), 'edge_ratio_p90': float(np.percentile(er, 90)),
                'frac_edge_gt1': float(np.mean(er > 1)),
                'frac_edge_gt1_half1': float(np.mean(er[p['RandomSubset'] == 1] > 1)),
                'frac_edge_gt1_half2': float(np.mean(er[p['RandomSubset'] == 2] > 1)),
                'frac_edge_gt1_view_max': float(np.nanmax(frac_by_view)), 'frac_edge_gt1_view_min': float(np.nanmin(frac_by_view)),
                'views_occupied': int(np.sum(np.bincount(vb, minlength=48) > 0)),
                'view_count_min': int(np.bincount(vb, minlength=48)[np.bincount(vb, minlength=48) > 0].min()),
            })
        row.update({'pmax_median': float(np.median(p['MaxValueProbDistribution'])),
                    'nsig_median': float(np.median(p['NrOfSignificantSamples']))})
        per.append(row)
    meta = {'run_dir': str(R), 'sym': a.sym, 'diameter_A': a.diameter, 'apix': apix, 'box': box, 'N': N, 'iters': its,
            'not_available': ['posterior mass by common parent', 'competing modes', 'within-mode spread']}
    np.savez_compressed(a.out_prefix + '.npz', names=names, half=P[its[0]]['RandomSubset'].astype(np.int8),
                        optics=P[its[0]]['OpticsGroup'].astype(np.int16),
                        defocus=((P[its[0]]['DefocusU'] + P[its[0]]['DefocusV']) / 2).astype(np.float32),
                        iters=np.array(its), **arr)
    Path(a.out_prefix + '.json').write_text(json.dumps({'meta': meta, 'updates': per}, indent=1))
    cols = ['iter', 'order', 'd_align_A', 'd_model_A', 'q', 'dtheta_deg_median', 'dtheta_deg_p90', 'edge_ratio_median',
            'edge_ratio_p90', 'frac_edge_gt1', 'frac_edge_gt1_view_min', 'frac_edge_gt1_view_max', 'pmax_median', 'nsig_median']
    f = lambda v: '—' if v is None else (f'{v:.3g}' if isinstance(v, float) else str(v))
    md = ['| ' + ' | '.join(cols) + ' |', '|' + '---|' * len(cols)] + ['| ' + ' | '.join(f(r.get(c)) for c in cols) + ' |' for r in per]
    Path(a.out_prefix + '.md').write_text('\n'.join(md) + '\n')
    print('\n'.join(md))


if __name__ == '__main__':
    main()
