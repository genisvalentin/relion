import sys, json, numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/src/wt/HARNESS/tests')
from d2s4_shadow import euler, sym_ops, ang_dist
for spec, sym, nat in [('ha', 'C3', 'cont'), ('rib', 'C1', 'cont')]:
    a, b = np.load(f'{spec}_F.npz'), np.load(f'{spec}_{nat}.npz')
    meta = {u['iter']: u['order'] for u in json.load(open(f'{spec}_F.json'))['updates']}
    ia = {n: i for i, n in enumerate(a['names'])}; idx = np.array([ia[n] for n in b['names']])
    dd = ang_dist(euler(a['rot'][-1][idx], a['tilt'][-1][idx], a['psi'][-1][idx]), euler(b['rot'][-1], b['tilt'][-1], b['psi'][-1]), sym_ops(sym))
    bad = dd > 10
    D = np.degrees(a['dtheta_rad'][:, idx]); its = [int(t) for t in a['iters']]
    last = np.full(len(idx), -1)
    for k, t in enumerate(its):
        m = np.nan_to_num(D[k]) > 11.25; last[m] = t
    print(f'{spec.upper()}: particles with F-vs-native final >10°: {bad.sum()} ({100*bad.mean():.1f}%); update of their LAST >11.25° change in F (order):')
    vals, cnt = np.unique(last[bad], return_counts=True)
    print('   ' + ', '.join(f'u{v}(o{meta.get(v,"-")}):{100*c/bad.sum():.0f}%' if v > 0 else f'never:{100*c/bad.sum():.0f}%' for v, c in zip(vals, cnt)))
    # same particles in native: did native also move them late?
    Dn = np.degrees(b['dtheta_rad']); itn = [int(t) for t in b['iters']]
    lastn = np.full(len(idx), -1)
    for k, t in enumerate(itn):
        m = np.nan_to_num(Dn[k]) > 11.25; lastn[m] = t
    vals, cnt = np.unique(lastn[bad], return_counts=True)
    metan = {u['iter']: u['order'] for u in json.load(open(f'{spec}_{nat}.json'))['updates']}
    print('   same particles, last >11.25° change in native: ' + ', '.join(f'u{v}(o{metan.get(v,"-")}):{100*c/bad.sum():.0f}%' if v > 0 else f'never:{100*c/bad.sum():.0f}%' for v, c in zip(vals, cnt)))
