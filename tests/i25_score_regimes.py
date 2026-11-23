#!/usr/bin/env python3
"""Score existing I25 timed outputs, without rerunning a refinement.

Usage: python3 tests/i25_score_regimes.py TESTBED RUN_ROOT > summary.json
RUN_ROOT contains G3/ and L5/. Compare to both the immediate parent and the
canonical pad-1 reference; report their verdicts separately, never average a fail.
"""
import json
import math
from pathlib import Path
import sys


def compare(a, b, tools, thresholds):
    def load(path):
        poses, px, loop = tools._load_poses(str(path / 'run_it001_data.star'), 'C1')
        if len(poses) != 1000 or loop.nrows != 1000:
            raise ValueError(f'Expected 1000 unique particles in {path}')
        return poses, px

    A, pa = load(a)
    B, pb = load(b)
    stats, names = tools._match_and_compare(A, B, tools.es.symmetry_operators('C1'), pa, pb)
    if len(names) != 1000:
        raise ValueError('Incomplete particle match')
    fsc = tools.compare_maps(str(a / 'run_it001_class001.mrc'), str(b / 'run_it001_class001.mrc'))['fsc']
    if not fsc or not all(v is not None and math.isfinite(v) for v in fsc):
        raise ValueError('Incomplete map FSC')

    def absmax(key):
        return max(abs(stats[key]['min']), abs(stats[key]['max']))

    ang = stats['angdist_geodesic_deg']
    metrics = dict(ang_p95_deg=ang['p95'], frac_gt_1deg=ang['frac_gt_1deg'],
                   shift_max_A=stats['shift_diff_angst']['max'],
                   dpmax_absmax=absmax('delta_maxValueProbDistribution'),
                   dloglik_absmax=absmax('delta_LogLikeliContribution'), map_fsc_min=min(fsc))
    if metrics.keys() != thresholds.keys() or not all(map(math.isfinite, metrics.values())):
        raise ValueError('Incomplete gate metrics')
    failed = [k for k, v in metrics.items() if (v < thresholds[k] if k == 'map_fsc_min' else v > thresholds[k])]
    return dict(reference=str(a), test=str(b), matched=len(names), metrics=metrics, failed=failed)


def main():
    tb, root = map(Path, sys.argv[1:])
    sys.path.insert(0, str(tb / 'tools'))
    import compare_runs
    gates = json.loads((tb / 'fixtures/thresholds_pad1.json').read_text())['regimes']
    results = []
    for regime in ('G3', 'L5'):
        base = tb / 'runs/baseline-noise-pad1' / regime / 'rep1'
        for rep in ('1', '2', '3'):
            parent = root / regime / 'Q5b-coarse-workspace' / rep
            test = root / regime / 'I25-align' / rep
            for a, b in ((parent, test), (base, test), (base, parent)):
                results.append(compare(a, b, compare_runs, gates[regime]['exact_thresholds']))
    print(json.dumps(results, indent=2, allow_nan=False))
    return int(any(r['failed'] for r in results))


if __name__ == '__main__':
    sys.exit(main())
