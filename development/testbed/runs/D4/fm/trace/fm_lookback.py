import sys, json, numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/src/wt/HARNESS/tests')
from d2s4_shadow import euler, sym_ops, ang_dist
for spec, sym, nat in [('bg','D2','cnf'),('ha', 'C3', 'cont'), ('rib', 'C1', 'cont')]:
    a, b = np.load(f'{spec}_F.npz'), np.load(f'{spec}_{nat}.npz')
    meta = {u['iter']: u['order'] for u in json.load(open(f'{spec}_F.json'))['updates']}
    ia = {n: i for i, n in enumerate(a['names'])}; idx = np.array([ia[n] for n in b['names']])
    dd = ang_dist(euler(a['rot'][-1][idx], a['tilt'][-1][idx], a['psi'][-1][idx]), euler(b['rot'][-1], b['tilt'][-1], b['psi'][-1]), sym_ops(sym))
    bad = dd > 10
    its = [int(t) for t in a['iters']]; D = np.degrees(np.nan_to_num(a['dtheta_rad'][:, idx]))
    k0 = next(k for k, t in enumerate(its) if meta.get(t, 0) >= 4)
    row = []
    for L in (1, 2, 3, 4):
        sel = (D[max(0, k0 - L):k0] > 11.25).any(axis=0)
        row.append(f'lookback {L}: flagged {100*sel.mean():.1f}% of particles, covers {100*sel[bad].mean():.0f}% of >10° disagreements')
    print(f'{spec.upper()} (switch at u{its[k0]}): ' + '; '.join(row))
