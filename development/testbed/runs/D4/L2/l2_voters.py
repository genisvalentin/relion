#!/usr/bin/env python3
"""D4 L2 (offline, predeclared 2026-11-26): who drives RELION's hidden-variable stability vote?
Per update t (changes t-1 -> t, i.e. the statistic RELION evaluates at the start of t+1 for the grid of t):
  RELION statistic  : mean symmetry-aware angular change (deg); offsets RMS per dimension sqrt(sum d^2 / (2N)) (A)
  ratios            : /fine angular step 360/(6*2^(order+1)); /fine offset step offset_step/2
  40% test          : ratio < 0.40 (per type)
  smallest test     : 1.03*current >= smallest-so-far at this order (reset at each order change, as RELION)
  hidden vote       : (orient 40% or smallest) and (offset 40% or smallest); class term ignored (single class, user)
Same recomputed on voter subsets: 'stable' = particles with dtheta <= 30 deg; trimmed = drop top 5% / 10% movers
(by angular change). Share of the mean angular change contributed by > 30 deg jumpers.
Inputs: harness trace npz (dtheta_rad, dshift_A) of native trajectories + the runs' sampling STARs."""
import json, re, sys
import numpy as np
def sv(path, label):
    m = re.search(r'^_%s\s+(\S+)' % label, open(path).read(), re.M); return float(m.group(1))
def stats(dth_deg, dsh):
    return float(np.mean(dth_deg)), float(np.sqrt(np.sum(dsh ** 2) / (2 * len(dsh))))
def run(name, npz, rundir):
    z = np.load(npz); its = list(z['iters'])
    out = []; smallest = {}
    prev_order = None
    for j, t in enumerate(its):
        if j == 0 or its[j - 1] != t - 1: continue
        order = int(sv(f'{rundir}/run_it{t:03d}_sampling.star', 'rlnHealpixOrder'))
        ostep = sv(f'{rundir}/run_it{t:03d}_sampling.star', 'rlnOffsetStep')
        local = order >= 4
        astep = 360. / (6 * 2 ** (order + 1)); tstep = ostep / 2.
        dth = np.degrees(z['dtheta_rad'][j]); dsh = z['dshift_A'][j]
        ok = np.isfinite(dth) & np.isfinite(dsh); dth, dsh = dth[ok], dsh[ok]
        order_sorted = np.argsort(dth)
        sets = {'all': np.ones(len(dth), bool), 'stable<=30': dth <= 30.}
        for f in (0.05, 0.10):
            m = np.ones(len(dth), bool); m[order_sorted[int(round((1 - f) * len(dth))):]] = False; sets[f'trim{int(f*100)}'] = m
        if order != prev_order: smallest = {}; prev_order = order
        row = {'iter': int(t), 'order': order, 'local': local, 'ang_step_fine': astep, 'off_step_fine': tstep,
               'median_dtheta': float(np.median(dth)), 'jump_frac': float(np.mean(dth > 30)),
               'jump_share_of_mean': float(dth[dth > 30].sum() / dth.sum()) if dth.sum() > 0 else 0.}
        for k, m in sets.items():
            a, o = stats(dth[m], dsh[m])
            ra, ro = a / astep, o / tstep
            sa, so = smallest.get((k, 'a'), 999.), smallest.get((k, 'o'), 999.)
            ta = ra < 0.40 or 1.03 * a >= sa; to = ro < 0.40 or 1.03 * o >= so
            row[k] = {'mean_ang': a, 'rms_off': o, 'r_ang': ra, 'r_off': ro, 'ang40': ra < 0.40, 'off40': ro < 0.40,
                      'ang_smallest': 1.03 * a >= sa, 'off_smallest': 1.03 * o >= so, 'vote': bool(ta and to)}
            smallest[(k, 'a')] = min(sa, a); smallest[(k, 'o')] = min(so, o)
        out.append(row)
    return out
if __name__ == '__main__':
    T = '/opt/relion-opt-tools/testbed/runs'
    cases = [('BG', f'{T}/D4/trace-native/bg.npz', f'{T}/D0/traj-bg-head-1/run'),
             ('HA', f'{T}/D4/trace-native/ha.npz', f'{T}/D0/traj-ha50k-head-1/run'),
             ('RIB', f'{T}/D4/trace-native/rib.npz', f'{T}/EMPIAR-10028/baseline-30k-r1')]
    res = {n: run(n, a, b) for n, a, b in cases}
    json.dump(res, open(f'{T}/D4/L2/l2_voters.json', 'w'), indent=1)
    L = ['# D4 L2 — voter analysis (offline)', '', '```', __doc__, '```', '']
    for n, rows in res.items():
        L += [f'## {n}', '', '| it | order | median dθ° | jumpers >30° | jumpers\' share of mean | mean dθ° all / stable | r_ang all / stable / trim5 | r_off all / stable | ang40 all/stable | vote all / stable / trim5 / trim10 |', '|---|---|---|---|---|---|---|---|---|---|']
        for r in rows:
            A, S, T5, T10 = r['all'], r['stable<=30'], r['trim5'], r['trim10']
            yn = lambda b: 'Y' if b else '·'
            L.append(f"| {r['iter']} | {r['order']}{' L' if r['local'] else ''} | {r['median_dtheta']:.2f} | {100*r['jump_frac']:.1f}% | {100*r['jump_share_of_mean']:.0f}% | {A['mean_ang']:.2f} / {S['mean_ang']:.2f} | {A['r_ang']:.2f} / {S['r_ang']:.2f} / {T5['r_ang']:.2f} | {A['r_off']:.2f} / {S['r_off']:.2f} | {yn(A['ang40'])}/{yn(S['ang40'])} | {yn(A['vote'])} / {yn(S['vote'])} / {yn(T5['vote'])} / {yn(T10['vote'])} |")
        L.append('')
    open(f'{T}/D4/L2/l2_voters.md', 'w').write('\n'.join(L)); print('\n'.join(L))
