#!/usr/bin/env python3
"""D4 F diagnosis (offline): per-update jumper/mover shares and final-pose disagreement F vs native.
mover threshold at the switch into local search = 6 x order-4 fine step = 11.25 deg (M2 rule)."""
import sys, json, numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/src/wt/HARNESS/tests')
from d2s4_shadow import euler, sym_ops, ang_dist
def orders(prefix):
    j = json.load(open(prefix + '.json'))
    u = j['updates'] if isinstance(j, dict) and 'updates' in j else j
    return {int(r['iter']): r for r in u} if isinstance(u, list) else {}
out = []
for spec, sym, nat in [('bg', 'D2', 'cnf'), ('ha', 'C3', 'cont'), ('rib', 'C1', 'cont')]:
    ops = sym_ops(sym)
    res = {}
    for arm in ('F', nat):
        z = np.load(f'{spec}_{arm}.npz'); res[arm] = z
    out.append(f'\n## {spec.upper()} ({sym})\n')
    for arm in ('F', nat):
        z = res[arm]; meta = orders(f'{spec}_{arm}')
        out.append(f'**{arm}**: update | order | median dθ° | >30° | >11.25° (M2 mover) | median pmax | median nsig')
        for k, t in enumerate(z['iters']):
            d = np.degrees(z['dtheta_rad'][k]); ok = np.isfinite(d)
            if ok.sum() == 0: continue
            o = meta.get(int(t), {}).get('order', '?')
            out.append(f'  {int(t)} | {o} | {np.median(d[ok]):.2f} | {100*np.mean(d[ok]>30):.1f}% | {100*np.mean(d[ok]>11.25):.1f}% | {np.nanmedian(z["pmax"][k]):.3f} | {np.nanmedian(z["nsig"][k]):.0f}')
    # final pose comparison (last trace row = last refinement update of each arm)
    a, b = res['F'], res[nat]
    ia = {n: i for i, n in enumerate(a['names'])}; idx = np.array([ia[n] for n in b['names']])
    Ea = euler(a['rot'][-1][idx], a['tilt'][-1][idx], a['psi'][-1][idx]); Eb = euler(b['rot'][-1], b['tilt'][-1], b['psi'][-1])
    dd = ang_dist(Ea, Eb, ops)
    # native repeat floor not available for HA/RIB; report distribution
    out.append(f'**final pose F vs {nat}** (n={len(dd)}): median {np.median(dd):.3f}°, >2° {100*np.mean(dd>2):.2f}%, >10° {100*np.mean(dd>10):.2f}%, >30° {100*np.mean(dd>30):.2f}%')
    # were the disagreeing particles movers at F's switch into local search?
    meta = orders(f'{spec}_F'); its = [int(t) for t in a['iters']]
    loc = [k for k, t in enumerate(its) if meta.get(t, {}).get('order', -1) >= 4]
    if loc:
        k0 = loc[0]  # first local update; mover test uses change at the update before (k0-1)
        dprev = np.degrees(a['dtheta_rad'][k0 - 1])[idx]
        bad = dd > 10
        out.append(f'  F switch to local at update {its[k0]}: movers by M2 rule (change at u{its[k0-1]} > 11.25°) {100*np.mean(dprev>11.25):.1f}%; '
                   f'of particles with final disagreement >10°: {100*np.mean(dprev[bad]>11.25) if bad.any() else float("nan"):.1f}% would be movers')
open('fm_diag.md', 'w').write('\n'.join(out)); print('\n'.join(out))
# native floor: trunk vs native continuation final poses
fl = []
for spec, sym, nat in [('bg', 'D2', 'cnf'), ('ha', 'C3', 'cont'), ('rib', 'C1', 'cont')]:
    a, b = np.load(f'{spec}_trunk.npz'), np.load(f'{spec}_{nat}.npz')
    ia = {n: i for i, n in enumerate(a['names'])}; idx = np.array([ia[n] for n in b['names']])
    dd = ang_dist(euler(a['rot'][-1][idx], a['tilt'][-1][idx], a['psi'][-1][idx]), euler(b['rot'][-1], b['tilt'][-1], b['psi'][-1]), sym_ops(sym))
    fl.append(f'**native floor {spec.upper()} trunk vs {nat}**: median {np.median(dd):.3f}°, >2° {100*np.mean(dd>2):.2f}%, >10° {100*np.mean(dd>10):.2f}%, >30° {100*np.mean(dd>30):.2f}%')
open('fm_diag.md', 'a').write('\n\n' + '\n'.join(fl)); print('\n'.join(fl))
