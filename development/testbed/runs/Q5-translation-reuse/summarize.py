import itertools
import json
from pathlib import Path
import re
import statistics
import subprocess
import sys

import numpy as np

R = Path(__file__).resolve().parent
T = R.parents[1]
sys.path.insert(0, str(T / 'tools'))
from parse_timers import parse_timers
from starfile_np import read_star

limits = json.loads((T / 'fixtures/thresholds_pad1.json').read_text())['regimes']
columns = ('AngleRot', 'AngleTilt', 'AnglePsi', 'OriginXAngst', 'OriginYAngst',
           'NrOfSignificantSamples', 'MaxValueProbDistribution',
           'LogLikeliContribution', 'NormCorrection')

def compare(regime, label, a, b, particles=1000):
    a, b = (run / 'run_it001' for run in (a, b))
    out = R / regime / 'comparisons' / label
    out.parent.mkdir(exist_ok=True)
    a_star, b_star = [Path(f'{x}_data.star') for x in (a, b)]
    a_map, b_map = [Path(f'{x}_class001.mrc') for x in (a, b)]
    with out.with_suffix('.log').open('w') as log:
        subprocess.run([sys.executable, str(T / 'tools/compare_runs.py'), str(a_star), str(b_star), '--sym', 'C1',
                        '--mapA', str(a_map), '--mapB', str(b_map), '--json', str(out.with_suffix('.json'))],
                       stdout=log, stderr=subprocess.STDOUT, check=True)
    data = json.loads(out.with_suffix('.json').read_text())
    d = data['A_vs_B']
    assert d['n_matched'] == d['n_A'] == d['n_B'] == particles
    absmax = lambda stats: max(abs(stats['min']), abs(stats['max']))
    metrics = {
        'ang_p95_deg': d['angdist_geodesic_deg']['p95'],
        'frac_gt_1deg': d['angdist_geodesic_deg']['frac_gt_1deg'],
        'shift_max_A': d['shift_diff_angst']['max'],
        'dpmax_absmax': absmax(d['delta_maxValueProbDistribution']),
        'dloglik_absmax': absmax(d['delta_LogLikeliContribution']),
        'map_fsc_min': min(x for x in data['maps']['fsc'] if x is not None),
    }
    gates = limits[regime]['exact_thresholds']
    passed = all(np.isfinite(v) and (v >= gates[k] if k == 'map_fsc_min' else v <= gates[k]) for k, v in metrics.items())
    arrays = []
    for star in (a_star, b_star):
        lp = read_star(star).block('particles').first_loop
        names = lp['rlnImageName']
        order = np.argsort(names)
        arrays.append((names[order], {col: lp['rln' + col][order] for col in columns if 'rln' + col in lp}))
    assert np.array_equal(arrays[0][0], arrays[1][0])
    ca, cb = arrays[0][1], arrays[1][1]
    assert ca.keys() == cb.keys()
    col_summary = {}
    for col, v in ca.items():
        w = cb[col]
        assert np.isfinite(v).all() and np.isfinite(w).all()
        # STAR precision only: RELION has already rounded its in-memory values on write.
        vb, wb = (np.ascontiguousarray(x, dtype=np.float64).view(np.uint64) for x in (v, w))
        dif = np.abs(v - w)
        col_summary[col] = {'changed_rows': int(np.count_nonzero(vb != wb)),
                            'max_abs': float(np.max(dif)),
                            'max_rel': float(np.max(dif / np.maximum(np.maximum(np.abs(v), np.abs(w)), 1e-30)))}
    return dict(label=label, pass_thresholds=passed, **metrics, n=d['n_matched'],
                star_byte_equal=a_star.read_bytes() == b_star.read_bytes(),
                map_byte_equal=a_map.read_bytes() == b_map.read_bytes(), columns=col_summary)

def timing(base, mode):
    rows = [(base / mode / f'rep{i}' / 'stdout.txt').read_text() for i in range(1, 4)]
    vals = {'wall': [float(re.search(r'WALL_SECONDS (\S+)', row)[1]) for row in rows]}
    for timer in ('expectation', 'maximization'):
        vals[timer] = [parse_timers(row)[0][timer] for row in rows]
    clocks = [line.split(',') for i in range(1, 4) for line in (base / mode / f'rep{i}' / 'gpu.csv').read_text().splitlines()]
    vals['sm_clock_mhz'] = [float(row[0]) for row in clocks if row[0].strip() != '[N/A]']
    vals['gpu_temp_c'] = [float(row[1]) for row in clocks if row[1].strip() != '[N/A]']
    vals['power_w'] = [float(row[2]) for row in clocks if row[2].strip() != '[N/A]']
    out = {key: dict(samples=v, median=statistics.median(v), iqr=float(np.percentile(v, 75)-np.percentile(v, 25)))
           for key, v in vals.items() if v}
    out['host_load'] = [next(l for l in (base / mode / f'rep{i}' / 'stderr.txt').read_text().splitlines() if l.startswith('HOST_LOADAVG ')) for i in range(1, 4)]
    return out

result = {}
failed = False
for g in ('G3', 'L5'):
    root = R / g / 'timed'
    rep = lambda mode, i: root / mode / f'rep{i}'
    ref = T / 'runs/baseline-noise-pad1' / g / 'rep1'
    pairs = {'off_on': [(rep('off', i), rep('on', i)) for i in range(1, 4)],
             'pad1_reference': [(ref, rep(mode, i)) for mode in ('off', 'on') for i in range(1, 4)],
             'check': [(R / g / 'check/off', R / g / 'check/on')]}
    for mode in ('off', 'on'):
        pairs[f'{mode}_{mode}'] = [(rep(mode, i), rep(mode, j)) for i, j in itertools.combinations(range(1, 4), 2)]
    result[g] = dict(timing={m: timing(root, m) for m in ('off', 'on')},
                     comparisons={key: [compare(g, f'{key}_{i}', a, b) for i, (a, b) in enumerate(rows, 1)]
                                  for key, rows in pairs.items()})
for control in ('skip_rotate', 'firstiter_cc'):
    root = R / 'L5' / 'controls'
    result['L5']['comparisons'][control] = [compare('L5', control, root / f'{control}-off', root / f'{control}-on', 200)]
(R / 'summary.json').write_text(json.dumps(result, indent=2) + '\n')
for g, d in result.items():
    print(g, {mode: {key: (stats['median'], stats['iqr']) for key, stats in row.items() if key != 'host_load'}
              for mode, row in d['timing'].items()})
    for key, reps in d['comparisons'].items():
        passed = all(row['pass_thresholds'] for row in reps)
        if key in ('off_on', 'check'):
            exact_cols = ('AngleRot', 'AngleTilt', 'AnglePsi', 'OriginXAngst', 'OriginYAngst', 'NrOfSignificantSamples')
            passed &= all(all(row['columns'][col]['changed_rows'] == 0 for col in exact_cols) for row in reps)
        failed |= not passed
        print(key, 'pass' if passed else 'fail', 'n_comparisons', len(reps),
              'pmax/dLL/FSC', max(r['dpmax_absmax'] for r in reps), max(r['dloglik_absmax'] for r in reps),
              min(r['map_fsc_min'] for r in reps),
              'worst changed rows:', {col: max(r['columns'][col]['changed_rows'] for r in reps) for col in reps[0]['columns']},
              'byte-equal STAR/map:', sum(r['star_byte_equal'] for r in reps), sum(r['map_byte_equal'] for r in reps))
raise SystemExit(int(failed))
