#!/usr/bin/env python3
"""Score A2 parity: for each regime compare <ref arm> vs <cand arm> (rep1) with tools/compare_runs.py and the
fixtures/thresholds_pad1.json exact_thresholds. Also reports whether run_it001_data.star is byte-identical.
Usage: a2_score.py CAMPAIGN REF_ARM CAND_ARM REGIME... (writes CAMPAIGN/<R>/compare_<ref>_vs_<cand>.json)"""
import json, os, subprocess, sys, filecmp
from pathlib import Path
T = Path('/opt/relion-opt-tools/testbed')
C = Path(sys.argv[1]); ref, cand = sys.argv[2], sys.argv[3]; regs = sys.argv[4:]
TH = json.load(open(T / 'fixtures/thresholds_pad1.json'))['regimes']
ok_all = True
print(f'Parity {cand} vs {ref} (campaign {C})\n')
print('| regime | data.star identical | ang p95 (°) | ang max (°) | frac >1° | shift max (Å) | |Δpmax| max | |ΔLL| max | nr-sig ratio min/max | map FSC min | verdict |')
print('|---|---|---|---|---|---|---|---|---|---|---|')
for R in regs:
    ra, rb = os.environ.get('A2_REP_REF', '1'), os.environ.get('A2_REP_CAND', '1')   # rep selection (floor: same arm r1 vs r2)
    a = C / R / ref / f'rep{ra}/run'; b = C / R / cand / f'rep{rb}/run'
    sfx = '' if (ra, rb) == ('1', '1') else f'_r{ra}r{rb}'
    out = C / R / f'compare_{ref}_vs_{cand}{sfx}.json'
    cmd = ['python3', '-B', str(T / 'tools/compare_runs.py'), '--sym', 'C1', '--json', str(out),
           str(a / 'run_it001_data.star'), str(b / 'run_it001_data.star')]
    if (a / 'run_it001_class001.mrc').exists() and (b / 'run_it001_class001.mrc').exists():
        cmd += ['--mapA', str(a / 'run_it001_class001.mrc'), '--mapB', str(b / 'run_it001_class001.mrc')]
    subprocess.run(cmd, check=True, stdout=open(C / R / f'compare_{ref}_vs_{cand}{sfx}.txt', 'w'))
    same = filecmp.cmp(a / 'run_it001_data.star', b / 'run_it001_data.star', shallow=False)
    d = json.load(open(out)); ab = d['A_vs_B']; th = TH[os.environ.get('A2_TH_REGIME', R)]['exact_thresholds']
    am = lambda k: max(abs(ab[k]['max']), abs(ab[k]['min']))
    fsc = None
    for v in d.values():
        if isinstance(v, dict) and isinstance(v.get('fsc'), list):
            fsc = min(x for x in v['fsc'] if x is not None)
    m = {'ang_p95_deg': ab['angdist_geodesic_deg']['p95'], 'frac_gt_1deg': ab['angdist_geodesic_deg']['frac_gt_1deg'],
         'shift_max_A': ab['shift_diff_angst']['max'], 'dpmax_absmax': am('delta_maxValueProbDistribution'),
         'dloglik_absmax': am('delta_LogLikeliContribution')}
    ok = all(m[k] <= th[k] for k in m) and (fsc is None or fsc >= th['map_fsc_min'])
    ok_all &= ok
    rs = ab['ratio_NrOfSignificantSamples']
    print(f"| {R} | {'yes' if same else 'no'} | {m['ang_p95_deg']:.3f} | {ab['angdist_geodesic_deg']['max']:.3f} | {m['frac_gt_1deg']:.4f} | {m['shift_max_A']:.3f} | "
          f"{m['dpmax_absmax']:.2e} | {m['dloglik_absmax']:.3g} | {rs['min']:.4f}/{rs['max']:.4f} | "
          f"{('%.7f' % fsc) if fsc is not None else 'n/a'} | {'PASS' if ok else 'FAIL'} |")
print(f"\nThresholds: fixtures/thresholds_pad1.json exact_thresholds. Overall: **{'PASS' if ok_all else 'FAIL'}**")
sys.exit(0 if ok_all else 1)
