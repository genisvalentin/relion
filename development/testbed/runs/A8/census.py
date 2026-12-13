#!/usr/bin/env python3
"""A8 census: compare dumped coarse diff2 slices (RELION_A2_DUMP_DIR, O*T float32 per particle and class) of the
candidate arms against arm d (exact FP32 direct form for every entry).
Usage: census.py ROOT REGIME...   arm dirs: ROOT/<REGIME>/<arm>/dump or ROOT/<REGIME>/<arm>  (REGIME '.' = ROOT/<arm>)
Per particle (d = reference scores, a = arm scores; rel = score - min, weights exp(-rel), NO priors):
  err      = a - d, measured relative to its value at d's minimum (a constant offset cancels in the weights)
  argmin   = whether the best coarse (orientation, translation) changes
  TV       = total-variation distance between the normalised coarse posteriors
  sig set  = smallest set holding 0.999 of the mass (adaptive_fraction); flips, flipped mass, and the I50 M2 screen
             (Jaccard, reference mass the arm drops, extra samples the arm adds)
Entries more than 60 nats above a slice's minimum (weight < 1e-26 of the peak) are left out of the mass sums.
Stratified by the reference posterior's pmax (max normalised weight)."""
import os, sys, glob, json
import numpy as np

FRAC = 0.999
CUT = 60.0
BINS = [(0.0, 0.05), (0.05, 0.2), (0.2, 0.5), (0.5, 1.01)]


def sigset(s):
    rel = s - s.min()
    keep = np.flatnonzero(rel < CUT)
    w = np.exp(-rel[keep])
    o = np.argsort(-w, kind='stable')
    cs = np.cumsum(w[o])
    n = int(np.searchsorted(cs, FRAC * cs[-1]) + 1)
    m = np.zeros(s.size, bool)
    m[keep[o[:n]]] = True
    p = np.zeros(s.size)
    p[keep] = w / cs[-1]
    return m, p, rel


def armdir(root, R, a):
    p = os.path.join(root, R, a, 'dump')
    return p if os.path.isdir(p) else os.path.join(root, R, a)


def main():
    root, regs = sys.argv[1], sys.argv[2:]
    out = {}
    for R in regs:
        ref = armdir(root, R, 'd')
        files = sorted(os.path.basename(f) for f in glob.glob(os.path.join(ref, '*.f32')))
        arms = [a for a in ('tn', 'fn', 't30') if os.path.isdir(armdir(root, R, a))]
        rows = {a: [] for a in arms}
        for fn in files:
            d = np.fromfile(os.path.join(ref, fn), np.float32).astype(np.float64)
            if d.size == 0:
                continue
            md, pd, reld = sigset(d)
            i0 = int(np.argmin(d))
            win = reld <= 30.0
            for a in arms:
                fa = os.path.join(armdir(root, R, a), fn)
                if not os.path.exists(fa):
                    continue
                x = np.fromfile(fa, np.float32).astype(np.float64)
                if x.size != d.size:
                    continue
                mx, px, _ = sigset(x)
                e = (x - d) - (x[i0] - d[i0])
                flip = md ^ mx
                union = int((md | mx).sum())
                rows[a].append(dict(pmax=float(pd.max()), nsig=int(md.sum()), n=int(d.size),
                                    jacc=float((md & mx).sum()) / union, disc_mass=float(pd[md & ~mx].sum()),
                                    extra=float((mx & ~md).sum()) / max(1, int(md.sum())),
                                    err_sig_max=float(np.abs(e[md]).max()), err_sig_rms=float(np.sqrt(np.mean(e[md] ** 2))),
                                    err_win_max=float(np.abs(e[win]).max()), err_all_max=float(np.abs(e).max()),
                                    argmin_changed=int(np.argmin(x) != i0), tv=float(0.5 * np.abs(pd - px).sum()),
                                    flips=int(flip.sum()), flip_mass=float(pd[flip].sum())))
        for a in arms:
            if not rows[a]:
                continue
            key = f'{R}/{a}'
            out[key] = rows[a]
            A = {k: np.array([r[k] for r in rows[a]]) for k in rows[a][0]}
            q = lambda v, p: float(np.quantile(v, p))
            print(f'### {key}: {len(rows[a])} particles, {A["n"][0]} coarse entries each; reference posterior pmax median {q(A["pmax"], .5):.3f}, '
                  f'0.999-set size median {int(q(A["nsig"], .5))}\n')
            print('| pmax bin | particles | score err in sig. set: rms median / max (nats) | err within 30 nats: max | best pose changed | '
                  'TV median / p99 / max | sig. flips mean / max | flipped mass median / max |')
            print('|---|---|---|---|---|---|---|---|')
            for lo, hi in BINS + [(0.0, 1.01)]:
                s = (A['pmax'] >= lo) & (A['pmax'] < hi)
                if not s.any():
                    continue
                lab = 'all' if (lo, hi) == (0.0, 1.01) else f'{lo:.2f}-{min(hi, 1):.2f}'
                print(f'| {lab} | {int(s.sum())} | {q(A["err_sig_rms"][s], .5):.2e} / {A["err_sig_max"][s].max():.2e} | '
                      f'{A["err_win_max"][s].max():.2e} | {int(A["argmin_changed"][s].sum())} | '
                      f'{q(A["tv"][s], .5):.2e} / {q(A["tv"][s], .99):.2e} / {A["tv"][s].max():.2e} | '
                      f'{A["flips"][s].mean():.2f} / {int(A["flips"][s].max())} | {q(A["flip_mass"][s], .5):.2e} / {A["flip_mass"][s].max():.2e} |')
            print(f'\nlargest score error anywhere in the slice: {A["err_all_max"].max():.3g} nats\n')
            print('M2 screen (I50 targets: Jaccard >= 0.999, discarded-mass increase <= 1e-4, extra fine samples <= 20%), coarse set, no priors:\n')
            print('| pmax bin | particles | Jaccard min | particles with Jaccard < 0.999 | discarded mass p99 / max | extra samples p99 / max |')
            print('|---|---|---|---|---|---|')
            for lo, hi in BINS + [(0.0, 1.01)]:
                s = (A['pmax'] >= lo) & (A['pmax'] < hi)
                if not s.any():
                    continue
                lab = 'all' if (lo, hi) == (0.0, 1.01) else f'{lo:.2f}-{min(hi, 1):.2f}'
                print(f'| {lab} | {int(s.sum())} | {A["jacc"][s].min():.4f} | {int((A["jacc"][s] < 0.999).sum())} | '
                      f'{q(A["disc_mass"][s], .99):.2e} / {A["disc_mass"][s].max():.2e} | {q(A["extra"][s], .99):.3f} / {A["extra"][s].max():.3f} |')
            print(flush=True)
    json.dump(out, open(os.path.join(root, 'census_' + '_'.join(r.replace('.', 'root') for r in regs) + '.json'), 'w'))


if __name__ == '__main__':
    main()
