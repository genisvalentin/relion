#!/usr/bin/env python3
"""D4 restart parity: compare --continue branches with their trunk against the native repeat spread (BG L3).

Usage: d4p3_parity.py --ckpt 3 --trunk TRUNK_ARM --native A,B,... ARM [ARM ...]
  (each *_ARM is a d0_fork/d4p3_fork arm dir with inventory/trajectory.json and run/pp)
Per update > ckpt: healpix order, current image size, model resolution, offset step, changes in angles, estimated
angular accuracy, half-map masked FSC 0.143/0.5 and mean FSC 60-120. Native envelope = [min, max] over the native
repeats (fresh runs, same fixture); its width is the native repeat spread. An arm passes when its schedule equals the
trunk's exactly, every per-update numeric value lies within the native envelope widened to include the trunk (so the
arm-vs-trunk difference is no larger than native-vs-native differences), and the final masked FSC 0.143/0.5 crossings
and mean FSC are within the native envelope (also printed: strict gate vs trunk via relopt.fsc_gate).
"""
import sys, json, argparse
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.artifacts import fsc_metrics, fsc_gate  # noqa: E402

KEYS = [('healpix_order', 'exact'), ('current_image_size', 'exact'), ('log_resolution_A', 'num'), ('offset_step_A', 'num'),
        ('d_angles_deg', 'num'), ('acc_angles_deg', 'num'), ('fsc0143_A', 'num'), ('fsc05_A', 'num'),
        ('mean_fsc_60_120', 'num')]

def traj(d):
    return {r['iter']: r for r in json.load(open(f'{d}/inventory/trajectory.json'))}

def num(x):
    try:
        x = float(x)
        return x if x == x else None
    except (TypeError, ValueError):
        return None

if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('--ckpt', type=int, default=3); ap.add_argument('--trunk', required=True)
    ap.add_argument('--native', required=True); ap.add_argument('arms', nargs='+'); a = ap.parse_args()
    nat = [d for d in a.native.split(',') if d]
    T = traj(a.trunk); N = [traj(d) for d in nat]
    sched = lambda t: ''.join(str(t[i]['healpix_order']) for i in sorted(t) if i >= 1)
    ok_all = True
    print(f'native repeats: {len(nat)}; schedules: ' + ', '.join(sorted(set(sched(t) for t in N))) + f'; trunk {sched(T)}')
    for arm in a.arms:
        A = traj(arm); fails = []
        if sched(A) != sched(T):
            fails.append(f'schedule {sched(A)} != trunk {sched(T)}')
        rows = []
        for it in sorted(i for i in A if i > a.ckpt):
            for k, kind in KEYS:
                v = A[it].get(k); tv = T.get(it, {}).get(k)
                if kind == 'exact':
                    if v != tv: fails.append(f'u{it} {k} {v} != trunk {tv}')
                    continue
                v = num(v); tv = num(tv); nv = [num(t.get(it, {}).get(k)) for t in N]; nv = [x for x in nv if x is not None]
                if v is None or not nv: continue
                lo, hi = min(nv + ([tv] if tv is not None else [])), max(nv + ([tv] if tv is not None else []))
                inside = lo - 1e-9 <= v <= hi + 1e-9
                rows.append((it, k, v, tv, min(nv), max(nv), inside))
                if not inside: fails.append(f'u{it} {k} {v:g} outside native+trunk [{lo:g}, {hi:g}]')
        fm = fsc_metrics(f'{arm}/run'); g = fsc_gate(f'{a.trunk}/run', f'{arm}/run')
        nf = [fsc_metrics(f'{d}/run') for d in nat]
        for k in ('masked_0143', 'masked_05', 'mean_fsc_60_120'):
            vals = [x[k] for x in nf]; lo, hi = min(vals), max(vals)
            inside = lo - 1e-9 <= fm[k] <= hi + 1e-9
            rows.append(('final', k, fm[k], fsc_metrics(f'{a.trunk}/run')[k], lo, hi, inside))
            if not inside: fails.append(f'final {k} {fm[k]:.4f} outside native [{lo:.4f}, {hi:.4f}]')
        ok = not fails; ok_all &= ok
        print(f'\n## {arm}\nschedule {sched(A)} ({len([i for i in A if i >= 1])} updates); strict gate vs trunk: '
              f"{'PASS' if g['pass_strict'] else 'FAIL'} (d0.143 {g['delta_0143']:+.4f}, d0.5 {g['delta_05']:+.4f}, "
              f"dmeanFSC {g['delta_mean_fsc']:+.4f}); 0.10 A gate {'PASS' if g['pass_010'] else 'FAIL'}")
        n_out = sum(1 for r in rows if not r[6])
        print(f'per-update/final values checked: {len(rows)}, outside envelope: {n_out}; VERDICT {"PASS" if ok else "FAIL"}')
        for f_ in fails[:40]: print('  -', f_)
        print('| update | metric | arm | trunk | native min | native max | in |'); print('|---|---|---|---|---|---|---|')
        for r in rows:
            print(f'| {r[0]} | {r[1]} | {r[2]:.4g} | {r[3] if r[3] is None else format(r[3], ".4g")} | {r[4]:.4g} | {r[5]:.4g} | {"y" if r[6] else "**n**"} |')
    sys.exit(0 if ok_all else 1)
