#!/usr/bin/env python3
"""Score q5b_parity.sh output against fixtures/thresholds_pad1.json exact_thresholds. Exit 1 on any failure."""
import json, sys
from pathlib import Path
C = Path(sys.argv[1]); regs = sys.argv[2:]
TH = json.load(open('/opt/relion-opt-tools/testbed/fixtures/thresholds_pad1.json'))['regimes']
ok_all = True
print('| regime | ang p95 (°) | frac >1° | shift max (Å) | |Δpmax| max | |ΔLL| max | nr-sig ratio min/max | map FSC min | verdict |')
print('|---|---|---|---|---|---|---|---|---|')
for R in regs:
    d = json.load(open(C / R / 'compare.json')); ab = d['A_vs_B']; th = TH[R]['exact_thresholds']
    am = lambda k: max(abs(ab[k]['max']), abs(ab[k]['min']))
    fsc = None
    for v in d.values():
        if isinstance(v, dict) and isinstance(v.get('fsc'), list):
            fsc = min(x for x in v['fsc'] if x is not None)
    if fsc is None:
        print(f'| {R} | map FSC missing | | | | | | | FAIL |'); ok_all = False; continue
    m = {'ang_p95_deg': ab['angdist_geodesic_deg']['p95'], 'frac_gt_1deg': ab['angdist_geodesic_deg']['frac_gt_1deg'],
         'shift_max_A': ab['shift_diff_angst']['max'], 'dpmax_absmax': am('delta_maxValueProbDistribution'),
         'dloglik_absmax': am('delta_LogLikeliContribution')}
    ok = all(m[k] <= th[k] for k in m) and (fsc is None or fsc >= th['map_fsc_min'])
    ok_all &= ok
    rs = ab['ratio_NrOfSignificantSamples']
    print(f"| {R} | {m['ang_p95_deg']:.3f} | {m['frac_gt_1deg']:.4f} | {m['shift_max_A']:.3f} | {m['dpmax_absmax']:.2e} | {m['dloglik_absmax']:.3f} | "
          f"{rs['min']:.4f}/{rs['max']:.4f} | {('%.7f' % fsc) if fsc is not None else 'n/a'} | {'PASS' if ok else 'FAIL'} |")
print(f"\nThresholds: `fixtures/thresholds_pad1.json` exact_thresholds per regime. Overall: **{'PASS' if ok_all else 'FAIL'}**")
sys.exit(0 if ok_all else 1)
