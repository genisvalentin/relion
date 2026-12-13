import json
import os
from pathlib import Path
import re
import subprocess
import sys

import numpy as np

T = Path('/opt/relion-opt-tools/testbed')
R = T / 'runs/A1'
sys.path.insert(0, str(T / 'tools'))
from parse_timers import parse_timers

limits = json.loads((T / 'fixtures/thresholds_pad1.json').read_text())['regimes']
report = {}
failed = False
for regime in ['G3', 'L5']:
    rg = R / regime
    text = (rg / 'diagnostic/live/stderr.txt').read_text()
    line, = re.findall(r'^A1_CHECK .+$', text, re.M)
    numbers = re.search(r'calls=(\d+) values=(\d+) nonfinite=(\d+) max_abs=([.\de+-]+) max_rel=([.\de+-]+).*max_abs\(d2-min \| d2-min<30\)=([.\de+-]+)', line)
    calls, values, nonfinite = map(int, numbers.groups()[:3])
    absmax, relmax, near_min = map(float, numbers.groups()[3:])
    diagnostic_ok = calls == 16 and values > 0 and nonfinite == 0 and absmax < 0.05 and relmax < 1e-5 and near_min < 0.05
    failed |= not diagnostic_ok
    metrics_all = []
    for i in range(1, 4):
        a, b = (rg / m / f'rep{i}' / 'run_it001' for m in ['base', 'a1'])
        path = rg / f'compare_rep{i}.json'
        cmd = [sys.executable, str(T / 'tools/compare_runs.py'), f'{a}_data.star', f'{b}_data.star', '--sym', 'C1',
                '--mapA', f'{a}_class001.mrc', '--mapB', f'{b}_class001.mrc', '--json', str(path)]
        with (rg / f'compare_rep{i}.txt').open('w') as log:
            subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, check=True)
        data = json.loads(path.read_text())
        d = data['A_vs_B']
        assert d['n_matched'] == d['n_A'] == d['n_B'] == 1000
        abs_max = lambda stats: max(abs(stats['min']), abs(stats['max']))
        metrics = {
            'ang_p95_deg': d['angdist_geodesic_deg']['p95'],
            'frac_gt_1deg': d['angdist_geodesic_deg']['frac_gt_1deg'],
            'shift_max_A': d['shift_diff_angst']['max'],
            'dpmax_absmax': abs_max(d['delta_maxValueProbDistribution']),
            'dloglik_absmax': abs_max(d['delta_LogLikeliContribution']),
            'map_fsc_min': min(x for x in data['maps']['fsc'] if x is not None),
        }
        passed = all((v >= limits[regime]['exact_thresholds'][k] if k == 'map_fsc_min' else
                      v <= limits[regime]['exact_thresholds'][k]) for k, v in metrics.items())
        failed |= not passed
        metrics_all.append(dict(rep=i, passed=passed, n_matched=d['n_matched'], **metrics,
                                ang_max_deg=d['angdist_geodesic_deg']['max'],
                                ratio_significant=d['ratio_NrOfSignificantSamples']))
    timing = {}
    for variant in ['base', 'a1']:
        rows = [((rg / variant / f'rep{i}' / 'stdout.txt').read_text()) for i in range(1, 4)]
        timers = [parse_timers(txt)[0] for txt in rows]
        vals = {'wall': [float(re.search(r'WALL_SECONDS (\S+)', txt)[1]) for txt in rows]}
        for timer in ('expectation', 'maximization'):
            vals[timer] = [row[timer] for row in timers]
        clocks = [line.split(',') for i in range(1, 4) for line in
                  (rg / variant / f'rep{i}' / 'gpu.csv').read_text().splitlines()]
        vals['sm_clock_mhz'] = [float(row[0]) for row in clocks]
        vals['gpu_temp_c'] = [float(row[1]) for row in clocks]
        vals['power_w'] = [float(row[2]) for row in clocks if row[2].strip() != '[N/A]']
        timing[variant] = {key: dict(median=float(np.median(v)), iqr=float(np.percentile(v, 75)-np.percentile(v, 25)), samples=v) for key, v in vals.items() if v}
    report[regime] = dict(live_scores=line, live_passed=diagnostic_ok, comparisons=metrics_all, timing=timing)
(R / 'summary.json').write_text(json.dumps(report, indent=2) + '\n')
for regime, d in report.items():
    print(regime, d['live_scores'], 'PASS' if d['live_passed'] else 'FAIL')
    print('comparisons', [{k: v for k, v in rep.items() if k != 'ratio_significant'} for rep in d['comparisons']])
    for mode, stats in d['timing'].items():
        print(mode, {k: (round(v['median'], 4), round(v['iqr'], 4)) for k, v in stats.items()})
raise SystemExit(int(failed))
