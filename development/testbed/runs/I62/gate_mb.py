#!/usr/bin/env python3
"""L3-MBRIB scoring summary against a native control: per-update wall and per-body POL-GATES deltas.

usage: gate_mb.py [--control DIR] RUN [RUN ...] [--json OUT]
Default control: runs/I62/baseline-288-r3/native-a (FIX-RIB-MB6K v3; FIX_RIB_VERSION=v2 selects baseline-288-r2). Every RUN needs body_fsc.json, exit.json and its
run_itNNN_optimiser.star files (kept by tools/clean_runs.py). Per-update wall = optimiser STAR mtime differences
(update k = it(k) - it(k-1); 'final' = run_optimiser.star - last numbered STAR). Gate: one-sided, a body passes when the
corrected masked crossing is at most 0.10 A coarser than the control at both 0.143 and 0.5 (POL-GATES).
"""
import json, os, re, sys
from pathlib import Path

T = Path('/opt/relion-opt-tools/testbed')


def walls(d):
    m = {}
    for f in d.glob('run_it[0-9][0-9][0-9]_optimiser.star'):
        m[int(re.search(r'run_it(\d+)_', f.name).group(1))] = f.stat().st_mtime
    its = sorted(m)
    w = {str(it): round(m[it] - m[its[k - 1]], 1) for k, it in enumerate(its) if k > 0}
    fin = d / 'run_optimiser.star'
    if fin.exists() and its:
        w['final'] = round(fin.stat().st_mtime - m[its[-1]], 1)
    return w


def main():
    args = sys.argv[1:]
    # default control follows FIX_RIB_VERSION (v3 default since 2026-12-09; v2 only for recorded v2 runs)
    ctrl = T / ('runs/I62/baseline-288-r2/native-a' if os.environ.get('FIX_RIB_VERSION', 'v3') == 'v2' else 'runs/I62/baseline-288-r3/native-a')
    out = None
    if '--control' in args:
        i = args.index('--control'); ctrl = Path(args[i + 1]).resolve(); del args[i:i + 2]
    if '--json' in args:
        i = args.index('--json'); out = Path(args[i + 1]); del args[i:i + 2]
    runs = [Path(a).resolve() for a in args]
    C = json.loads((ctrl / 'body_fsc.json').read_text())
    res = {'control': str(ctrl), 'control_wall_s': json.loads((ctrl / 'exit.json').read_text())['wall_s'],
           'control_updates': walls(ctrl), 'runs': {}}
    print(f"control {ctrl.relative_to(T)}: launch wall {res['control_wall_s']:.1f} s")
    print('updates', ' '.join(f'{k}:{v:.0f}' for k, v in res['control_updates'].items()))
    for r in runs:
        F = json.loads((r / 'body_fsc.json').read_text())
        ex = json.loads((r / 'exit.json').read_text())
        rows, ok = {}, True
        for body in C:
            d143 = F[body]['fsc143'] - C[body]['fsc143']
            d50 = F[body]['fsc50'] - C[body]['fsc50']
            p = d143 <= 0.10 and d50 <= 0.10
            ok &= p
            rows[body] = dict(d143=round(d143, 3), d50=round(d50, 3), passed=p)
        res['runs'][str(r)] = dict(wall_s=ex['wall_s'], exit_code=ex.get('exit_code'), updates=walls(r), bodies=rows, passed=ok)
        print(f"\n{r.relative_to(T)}: exit {ex.get('exit_code')}, launch wall {ex['wall_s']:.1f} s "
              f"({100 * (ex['wall_s'] / res['control_wall_s'] - 1):+.1f}%, {res['control_wall_s'] / ex['wall_s']:.2f}x)")
        print('updates', ' '.join(f'{k}:{v:.0f}' for k, v in res['runs'][str(r)]['updates'].items()))
        for body, x in rows.items():
            print(f"  {body:9s} d0.143 {x['d143']:+.3f}  d0.5 {x['d50']:+.3f}  {'pass' if x['passed'] else 'FAIL'}")
        print('  gates:', 'pass' if ok else 'FAIL')
    if out:
        out.write_text(json.dumps(res, indent=2) + '\n')


if __name__ == '__main__':
    main()
