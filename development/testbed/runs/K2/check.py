#!/usr/bin/env python3
"""K2 correctness gate: compare_runs JSON vs exact thresholds (thresholds_pad1.json) + model.star sigma2-noise check (wavg output).
usage: check.py <cmp.json> <regime> <baseOUTDIR> <newOUTDIR>"""
import json, sys, numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/tools')
import starfile_np as sfp
cmp_, reg, A, B = sys.argv[1:5]
d = json.load(open(cmp_)); thr = json.load(open('/opt/relion-opt-tools/testbed/fixtures/thresholds_pad1.json'))['regimes'][reg]['exact_thresholds']
ab = d['A_vs_B']
m = {
 'ang_p95_deg': ab['angdist_geodesic_deg']['p95'],
 'frac_gt_1deg': ab['angdist_geodesic_deg']['frac_gt_1deg'],
 'shift_max_A': ab['shift_diff_angst']['max'],
 'dpmax_absmax': max(abs(ab['delta_maxValueProbDistribution']['max']), abs(ab['delta_maxValueProbDistribution']['min'])),
 'dloglik_absmax': max(abs(ab['delta_LogLikeliContribution']['max']), abs(ab['delta_LogLikeliContribution']['min'])),
 'map_fsc_min': min(d['maps']['fsc']),
}
ok = True; out = {}
for k, v in m.items():
    t = thr[k]; good = (v >= t) if k == 'map_fsc_min' else (v <= t)
    ok &= good; out[k] = (v, t, good)
    print('  %-15s %.10g  thr %.6g  %s' % (k, v, t, 'ok' if good else 'FAIL'))
def col(f, block, c):
    sf = sfp.read_star(f); return np.asarray(sf.block(block).first_loop[c], float)
sa = col(A + '/run_it001_model.star', 'data_model_optics_group_1', 'rlnSigma2Noise')
sb = col(B + '/run_it001_model.star', 'data_model_optics_group_1', 'rlnSigma2Noise')
nz = sa > 0
rel = float(np.max(np.abs(sb[nz] - sa[nz]) / sa[nz])) if nz.any() else 0.0
print('  sigma2noise max rel diff %.3g (wavg output; informational)' % rel)
print('PASS' if ok else 'FAIL')
json.dump({'metrics': out, 'sigma2noise_maxrel': rel, 'pass': bool(ok)}, open(cmp_.replace('.json', '_gate.json'), 'w'), indent=1)
