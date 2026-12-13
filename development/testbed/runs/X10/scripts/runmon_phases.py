#!/usr/bin/env python3
"""Per-phase GPU utilisation (nvidia-smi utilization.gpu, 10 s samples) and CPU cores busy (cgroup usage delta)
from tools/runmon.sh output, phases delimited by run_it*_optimiser.star mtimes. usage: runmon_phases.py RUN_DIR"""
import sys, glob, os, re, csv
run = sys.argv[1]; rd = os.path.join(run, 'run')
mt = {int(re.search(r'run_it(\d+)_', f).group(1)): os.path.getmtime(f) for f in glob.glob(rd + '/run_it*_optimiser.star')}
fin = os.path.join(rd, 'run_optimiser.star')
rows = list(csv.DictReader(open(os.path.join(run, 'runmon.csv'))))
pts = [(float(r['epoch']), float(r['util']) if r['util'] not in ('', 'NA') else None, float(r['cg_usage_s'])) for r in rows]
def order_of(it):
    try: return int(re.search(r'_rlnHealpixOrder\s+(\d+)', open(f'{rd}/run_it{it:03d}_sampling.star').read()).group(1))
    except Exception: return None
phases = {}
for it in sorted(mt):
    if it == 0: continue
    key = 'it1' if it == 1 else f'order {order_of(it)}'
    phases.setdefault(key, []).append((mt[it - 1], mt[it]))
if os.path.exists(fin): phases['final'] = [(mt[max(mt)], os.path.getmtime(fin))]
print(f"{'phase':10s} {'wall s':>8s} {'GPU util %':>10s} {'CPU cores':>9s} samples")
for key, ivs in phases.items():
    u = []; cpu = 0.; dt = 0.
    for a, b in ivs:
        sel = [p for p in pts if a <= p[0] <= b]
        u += [p[1] for p in sel if p[1] is not None]
        for p, q in zip(sel, sel[1:]): cpu += q[2] - p[2]; dt += q[0] - p[0]
    wall = sum(b - a for a, b in ivs)
    print(f"{key:10s} {wall:8.1f} {sum(u)/max(len(u),1):10.0f} {cpu/max(dt,1e-9):9.1f} {len(u)}")
