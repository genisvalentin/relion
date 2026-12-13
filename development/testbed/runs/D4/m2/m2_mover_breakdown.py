#!/usr/bin/env python3
"""Detailed mover-cohort breakdown of the prediction test for D4 M2/MG2."""
import sys
import numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/src/wt/HARNESS/tests')
from d2s4_shadow import euler, sym_ops, ang_dist  # noqa: E402

FM_T = '/opt/relion-opt-tools/testbed/runs/D4/fm/trace'
M2_T = '/opt/relion-opt-tools/testbed/runs/D4/m2/trace'
M2_R = '/opt/relion-opt-tools/testbed/runs/D4/m2'


def movers_set(run_dir, k):
    out = {}
    for it in (k, k + 1):
        p = f'{run_dir}/run_it{it:03d}_data.star'
        txt = open(p).read()
        blk = txt[txt.index('data_particles'):].splitlines()
        cols = [l.split()[0] for l in blk if l.startswith('_rln')]
        inm = cols.index('_rlnImageName')
        ist = cols.index('_rlnD4MoverStreak')
        s = set()
        for l in blk:
            if l.strip() and not l.startswith(('_', 'loop_', 'data_', '#')):
                r = l.split()
                if len(r) == len(cols) and int(r[ist]) == 1:
                    s.add(r[inm])
        out[it] = s
    return out[k], out[k + 1], out[k] | out[k + 1]


def main():
    for sp, sym, nat, k, arms in [
        ('bg', 'D2', 'cnf', 6, ['M2', 'MG2', 'M2-2', 'MG2-2']),
        ('ha', 'C3', 'cont', 7, ['M2', 'MG2']),
        ('rib', 'C1', 'cont', 10, ['M2', 'MG2']),
    ]:
        ops = sym_ops(sym)
        zn = np.load(f'{FM_T}/{sp}_{nat}.npz')
        zf = np.load(f'{FM_T}/{sp}_F.npz')
        names = zn['names']
        En = euler(zn['rot'][-1], zn['tilt'][-1], zn['psi'][-1])
        Ef = euler(zf['rot'][-1], zf['tilt'][-1], zf['psi'][-1])
        dd_fn = ang_dist(Ef, En, ops)
        bad_f = dd_fn > 10.0
        print(f'=== {sp.upper()} (F >10 deg: {bad_f.sum()} / {len(names)} = {100*bad_f.mean():.2f}%) ===')
        for a in arms:
            za = np.load(f'{M2_T}/{sp}_{a}.npz')
            Ea = euler(za['rot'][-1], za['tilt'][-1], za['psi'][-1])
            dd_an = ang_dist(Ea, En, ops)
            mk, mk1, m_any = movers_set(f'{M2_R}/{sp}/{a}/run', k)
            is_m = np.array([nm in m_any for nm in names])
            in_bf_and_m = np.logical_and(bad_f, is_m)
            rec_all = np.logical_and(bad_f, dd_an <= 10.0)
            rec_from_m = np.logical_and(in_bf_and_m, dd_an <= 10.0)
            rec_non_m = np.logical_and(np.logical_and(bad_f, ~is_m), dd_an <= 10.0)
            both = len(mk.intersection(mk1))
            print(f'  {a}: movers k={len(mk)}, k+1={len(mk1)}, union={len(m_any)} ({100*is_m.mean():.2f}%), both={both}; '
                  f'F>10 in union={in_bf_and_m.sum()}/{bad_f.sum()} ({100*in_bf_and_m.sum()/bad_f.sum():.2f}%); '
                  f'recovered total={rec_all.sum()}/{bad_f.sum()} ({100*rec_all.sum()/bad_f.sum():.2f}%), '
                  f'from movers={rec_from_m.sum()} ({100*rec_from_m.sum()/max(1,in_bf_and_m.sum()):.2f}% of F>10 movers), '
                  f'from non-movers={rec_non_m.sum()}')


if __name__ == '__main__':
    main()
