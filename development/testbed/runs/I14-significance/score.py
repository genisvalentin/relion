#!/usr/bin/env python3
import json
import math
from pathlib import Path
import sys

t = Path(sys.argv[1]); sys.path.insert(0, str(t / 'tools'))
import compare_runs as tools
gates = json.loads((t / 'fixtures/thresholds_pad1.json').read_text())['regimes']
root = t / 'runs/I14-significance/L2'
results = {}
for case in ('G3', 'L5', 'cc', 'single'):
    a, b = (root / case / x for x in ('baseline', 'fixed'))
    def load(d):
        poses, px, loop = tools._load_poses(str(d / 'run_it001_data.star'), 'C1')
        assert len(poses) == loop.nrows == (1000 if case in gates else 200), d
        return poses, px
    A, pa = load(a); B, pb = load(b)
    stats, names = tools._match_and_compare(A, B, tools.es.symmetry_operators('C1'), pa, pb)
    assert len(names) == len(A) == len(B), case
    fsc = tools.compare_maps(str(a / 'run_it001_class001.mrc'), str(b / 'run_it001_class001.mrc'))['fsc']
    assert fsc and all(v is not None and math.isfinite(v) for v in fsc), case
    def absmax(key):
        return max(abs(stats[key]['min']), abs(stats[key]['max']))
    ang = stats['angdist_geodesic_deg']
    metrics = dict(ang_p95_deg=ang['p95'], frac_gt_1deg=ang['frac_gt_1deg'],
                   shift_max_A=stats['shift_diff_angst']['max'],
                   dpmax_absmax=absmax('delta_maxValueProbDistribution'),
                   dloglik_absmax=absmax('delta_LogLikeliContribution'), map_fsc_min=min(fsc))
    assert all(map(math.isfinite, metrics.values())), case
    threshold = gates[case if case in gates else 'G3']['exact_thresholds']
    failed = [k for k, v in metrics.items() if (v < threshold[k] if k == 'map_fsc_min' else v > threshold[k])]
    results[case] = dict(matched=len(names), metrics=metrics, failed=failed,
                         threshold_source=case if case in gates else 'G3 (control screen)')
print(json.dumps(results, indent=2, allow_nan=False))
sys.exit(int(any(x['failed'] for x in results.values())))
