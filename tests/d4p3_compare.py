#!/usr/bin/env python3
"""D4 pass 3: per-update and final comparison of BG L3 arms (trunk / --continue branches / reference runs).

Usage: d4p3_compare.py [--from K] [--ckpt C] NAME=ARM_DIR ...   (ARM_DIR contains run/, run.log, inventory/)
Prints (markdown): summary per arm (updates, schedule, wall, suffix wall, final masked FSC 0.143/0.5 crossings and mean
FSC 60-120, pass-3 totals) and a per-update table from update K on (order, local, image size, model resolution,
half-map masked FSC 0.143/0.5, mean FSC, changes in angles, next angular step/local decision, pass-3 parents/children/ms).
Suffix wall: launcher WALL_SECONDS for --continue branches; for a full run, run end (final run_data.star mtime) minus
mtime(run_it<ckpt>_optimiser.star).
"""
import sys, os, re, json, glob, argparse
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.artifacts import fsc_metrics  # noqa: E402

def load(name, d, ckpt):
    a = {'name': name, 'dir': d}
    a['traj'] = {r['iter']: r for r in json.load(open(f'{d}/inventory/trajectory.json'))}
    log = open(f'{d}/run.log', errors='replace').read()
    m = re.search(r'^WALL_SECONDS (\S+)', log, re.M); a['wall'] = float(m.group(1)) if m else None
    a['continue'] = '--continue' in log or os.path.islink(f'{d}/run/run_it000_optimiser.star')
    a['p3'] = {int(m.group(1)): m.groupdict() for m in re.finditer(
        r'D4P3 it=(\d+) active=(?P<active>\d) parents=(?P<parents>\d+) children=(?P<children>\d+) pass3_ms=(?P<ms>[\d.]+)', log)}
    fin = f'{d}/run/run_data.star'
    ck = f'{d}/run/run_it{ckpt:03d}_optimiser.star'
    if not a['continue'] and os.path.exists(fin) and os.path.exists(ck):
        a['suffix_wall'] = os.path.getmtime(fin) - os.path.getmtime(ck)
    else:
        a['suffix_wall'] = a['wall']
    a['fsc'] = fsc_metrics(f'{d}/run')
    return a

def f(x, fmt='{:.3f}'):
    try:
        return fmt.format(x) if x is not None and x == x else '–'
    except (TypeError, ValueError):
        return str(x)

if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('--from', dest='frm', type=int, default=4)
    ap.add_argument('--ckpt', type=int, default=3); ap.add_argument('arms', nargs='+'); a = ap.parse_args()
    arms = [load(*s.split('=', 1), a.ckpt) for s in a.arms]
    print('| arm | updates | schedule | wall s | suffix wall s | pass-3 ms (sum) | final masked 0.143 Å | 0.5 Å | mean FSC 60-120 |')
    print('|---|---|---|---|---|---|---|---|---|')
    for x in arms:
        its = sorted(i for i in x['traj'] if i >= 1)
        sched = ''.join(str(x['traj'][i]['healpix_order']) for i in its)
        p3ms = sum(float(v['ms']) for v in x['p3'].values()) if x['p3'] else None
        print(f"| {x['name']} | {len(its)} | {sched} | {f(x['wall'], '{:.1f}')} | {f(x['suffix_wall'], '{:.1f}')} | "
              f"{f(p3ms, '{:.0f}')} | {f(x['fsc']['masked_0143'])} | {f(x['fsc']['masked_05'])} | {f(x['fsc']['mean_fsc_60_120'], '{:.4f}')} |")
    print()
    maxit = max(max(x['traj']) for x in arms)
    cols = ['order', 'local', 'img', 'res Å', 'FSC0.143 Å', 'FSC0.5 Å', 'meanFSC', 'dAng°', 'next step/local', 'p3 parents/children/ms']
    print('| update | arm | ' + ' | '.join(cols) + ' |'); print('|---|---|' + '---|' * len(cols))
    for it in range(a.frm, maxit + 1):
        for x in arms:
            r = x['traj'].get(it)
            if r is None: continue
            p = x['p3'].get(it)
            prev = x['traj'].get(it - 1, {})
            print(f"| {it} | {x['name']} | {r['healpix_order']} | {'L' if prev.get('next_local') else 'G'} | {r['current_image_size']} | "
                  f"{f(r['model_resolution_A'])} | {f(r.get('fsc0143_A'))} | {f(r.get('fsc05_A'))} | {f(r.get('mean_fsc_60_120'), '{:.4f}')} | "
                  f"{f(r.get('d_angles_deg'), '{:.2f}')} | {r.get('next_angular_step', '')}/{'L' if r.get('next_local') else 'G'} | "
                  f"{(p['parents'] + '/' + p['children'] + '/' + p['ms']) if p and p['active'] == '1' else ''} |")
