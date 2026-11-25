#!/usr/bin/env python3
"""D2 slice 4, step 1 (shadow): which particles vote on global grid advancement?

Offline, from the per-iteration run_itNNN_data.star of a slice-3 control trajectory. No run is modified.

Predeclared (2026-11-25, before evaluating any alternative vote):
  Per-particle change d_i(t) = RELION's HealpixSampling::calculateAngularDistance between the best pose of iteration
  t-1 and t (symmetry-aware: minimum over point-group operations of the mean angle between corresponding rows of the
  two Euler matrices). Defined for t >= 2 (it01 is the CC iteration; it00 carries no poses).
  "Settled" test, as slice 3: V(t) > (1 - 0.15) * V(t-1), both updates at the same HEALPix order. Eligible: global phase,
  t >= 4 (so that history t-1, t-2 exists for vote c).
  Votes:
    (a) equal weight, all particles: V = mean d_i. Must reproduce RELION's logged "Changes in angles" (control check).
    (b') pmax-weighted proxy of kappa: V = sum p_i d_i / sum p_i, p_i = rlnMaxValueProbDistribution of the update in
         which d_i(t) arises; floor N_eff = (sum p)^2 / sum p^2 >= max(1000, 0.01 N). NOT the kappa of D2 (needs wavg
         instrumentation); it is the cheapest sharp-posterior weight and is only a screen.
    (c) R1 exclusion: particles "chronically unstable" at decision t = d_i > 2 x angular step of the current order in
         BOTH t-1 and t-2 (history only). V(t) and V(t-1) are means over the same complement set. Floor: complement
         >= max(1000, 0.5 N). Below a floor -> "use slice 3".
  Target checkpoints (diagnostic, from EXP-D2-S2/S3): beta-gal order 2 decision at t=5 -> want SETTLED (advance);
  HA order 3 decision at t=9 -> want FALLING (hold). A candidate must satisfy both.
Usage: d2s4_shadow.py RUN_DIR SYM(D2|C3|C1) [--orders ITERS...] > table
"""
import sys, re, glob, json
import numpy as np


def read_star_particles(path):
    txt = open(path).read()
    blk = txt[txt.index('data_particles'):]
    lines = blk.splitlines()
    cols = [l.split()[0] for l in lines if l.startswith('_rln')]
    rows = [l.split() for l in lines if l.strip() and not l.startswith(('_', 'loop_', 'data_', '#'))]
    rows = [r for r in rows if len(r) == len(cols)]
    ix = {c: i for i, c in enumerate(cols)}
    name = [r[ix['_rlnImageName']] for r in rows]
    get = lambda c: np.array([float(r[ix[c]]) for r in rows])
    return name, get('_rlnAngleRot'), get('_rlnAngleTilt'), get('_rlnAnglePsi'), get('_rlnMaxValueProbDistribution')


def euler(rot, tilt, psi):
    a, b, g = np.radians(rot), np.radians(tilt), np.radians(psi)
    ca, sa, cb, sb, cg, sg = np.cos(a), np.sin(a), np.cos(b), np.sin(b), np.cos(g), np.sin(g)
    cc, cs, sc, ss = cb * ca, cb * sa, sb * ca, sb * sa
    E = np.empty(rot.shape + (3, 3))
    E[..., 0, 0] = cg * cc - sg * sa; E[..., 0, 1] = cg * cs + sg * ca; E[..., 0, 2] = -cg * sb
    E[..., 1, 0] = -sg * cc - cg * sa; E[..., 1, 1] = -sg * cs + cg * ca; E[..., 1, 2] = sg * sb
    E[..., 2, 0] = sc; E[..., 2, 1] = ss; E[..., 2, 2] = cb
    return E


def sym_ops(sym):
    I = np.eye(3)
    rz = lambda t: np.array([[np.cos(t), -np.sin(t), 0], [np.sin(t), np.cos(t), 0], [0, 0, 1]])
    if sym == 'C1': return [I]
    if sym.startswith('C'):
        n = int(sym[1:]); return [rz(2 * np.pi * k / n) for k in range(n)]
    if sym == 'D2':
        return [I, np.diag([-1, -1, 1.]), np.diag([1, -1, -1.]), np.diag([-1, 1, -1.])]
    raise ValueError(sym)


def ang_dist(E1, E2, ops):
    best = None
    for R in ops:
        E2p = E2 @ R  # Euler_apply_transf with L = identity (point groups)
        dots = np.clip(np.einsum('nij,nij->ni', E1, E2p), -1, 1)  # row-wise dot products
        d = np.degrees(np.arccos(dots)).mean(axis=1)
        best = d if best is None else np.minimum(best, d)
    return best


def main():
    run, sym = sys.argv[1], sys.argv[2]
    ops = sym_ops(sym)
    files = sorted(glob.glob(f'{run}/run_it0*_data.star'))
    its = [int(re.search(r'it(\d+)', f).group(1)) for f in files]
    data = {}
    for it, f in zip(its, files):
        if it == 0: continue
        n, r, t, p, pm = read_star_particles(f)
        o = np.argsort(n)
        data[it] = (np.array(n)[o], euler(r[o], t[o], p[o]), pm[o])
    order = {}
    for it in data:
        s = open(f'{run}/run_it{it:03d}_sampling.star').read()
        order[it] = int(re.search(r'_rlnHealpixOrder\s+(\S+)', s).group(1))
    d, pmx = {}, {}
    for it in sorted(data):
        if it - 1 in data:
            assert (data[it][0] == data[it - 1][0]).all()
            d[it] = ang_dist(data[it][1], data[it - 1][1], ops)
            pmx[it] = data[it][2]
    N = len(next(iter(d.values())))
    rows = []
    for t in sorted(d):
        row = {'t': t, 'order': order[t], 'Va': float(d[t].mean())}
        if t >= 4 and t - 1 in d and t - 2 in d and order[t] == order[t - 1]:
            step = 360. / (6 * 2 ** order[t])  # HEALPix angular step of this order (without oversampling)
            # (a)
            row['a_ratio'] = d[t].mean() / d[t - 1].mean()
            # (b')
            w1, w0 = pmx[t], pmx[t - 1]
            neff = min(w1.sum() ** 2 / (w1 ** 2).sum(), w0.sum() ** 2 / (w0 ** 2).sum())
            row['b_neff'] = float(neff)
            row['b_ratio'] = float((w1 * d[t]).sum() / w1.sum() / ((w0 * d[t - 1]).sum() / w0.sum())) if neff >= max(1000, 0.01 * N) else None
            # (c)
            unstable = (d[t - 1] > 2 * step) & (d[t - 2] > 2 * step)
            keep = ~unstable
            row['c_excluded'] = int(unstable.sum())
            row['c_ratio'] = float(d[t][keep].mean() / d[t - 1][keep].mean()) if keep.sum() >= max(1000, 0.5 * N) else None
            for k in ('a', 'b', 'c'):
                r = row[k + '_ratio']
                row[k + '_vote'] = 'slice3' if r is None else ('SETTLED' if r > 0.85 else 'falling')
        rows.append(row)
    print(json.dumps({'N': N, 'sym': sym, 'rows': rows}, indent=1))


if __name__ == '__main__':
    main()
