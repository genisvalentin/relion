#!/usr/bin/env python3
"""Per-run D5 reports: refine_report table/compare + gate vs N, nsig, W10, own wall.

Usage: analyse.py SPEC LABEL=RUNDIR [LABEL=RUNDIR ...] [--ref N] [--repeats N,N-2]
Writes <testbed>/runs/D5/reports/<SPEC>/{tables/,report.md,compare.md,fsc.svg,summary.json}
"""
import argparse, json, math, os, subprocess, sys
import numpy as np

T = '/opt/relion-opt-tools/testbed'
sys.path.insert(0, os.path.join(T, 'tools'))
sys.path.insert(0, os.path.join(T, 'runs', 'D4', 'jumpers'))
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
import euler_sym
from jumpers import load_poses, match, dist
from relopt.artifacts import fsc_metrics, fsc_gate

SYM = {'bg': 'D2', 'ha': 'C3', 'rib': 'C1'}


def run_rows(label, tabdir):
    """own wall + updates + schedule from refine_report table json (cached)."""
    j = os.path.join(tabdir, label + '.json')
    d = json.load(open(j))
    its = [r for r in d if r['iter'] != 'final']
    own = [r for r in its if r['src'] == 'own']
    fin = [r for r in d if r['iter'] == 'final']
    wall = (fin[0]['cum_s'] if fin else sum(r.get('wall_s') or 0 for r in own))
    sched = ''.join(str(r['hp']) for r in its[1:] if r.get('hp') is not None)
    return dict(updates=len(own), schedule=sched, wall_own_s=round(wall, 1),
                last=its[-1]['iter'], first_local=next((r['iter'] for r in its if r['local'] == 'yes'), None))


def nsig_median(rundir, lo=4, hi=10):
    vals = []
    for it in range(lo, hi + 1):
        p = os.path.join(rundir, 'run', 'run_it%03d_data.star' % it)
        if not os.path.exists(p):
            continue
        n, _, _, s = load_poses(p)
        s = s[np.isfinite(s)]
        if len(s):
            vals.append(float(np.median(s)))
    return float(np.median(vals)) if vals else float('nan')


def w10(rundir, refrun, sym):
    ops = euler_sym.symmetry_operators(sym)
    last = max(int(f[6:9]) for f in os.listdir(os.path.join(rundir, 'run'))
               if f.startswith('run_it') and f.endswith('_data.star'))
    reflast = max(int(f[6:9]) for f in os.listdir(os.path.join(refrun, 'run'))
                  if f.startswith('run_it') and f.endswith('_data.star'))
    rn, rp, _, _ = load_poses(os.path.join(refrun, 'run', 'run_it%03d_data.star' % reflast))
    n, p, _, _ = load_poses(os.path.join(rundir, 'run', 'run_it%03d_data.star' % last))
    ia, ib = match(n, rn)
    d = dist(p[ia], rp[ib], ops)
    return float(np.mean(d > 10.0)), float(np.mean(d > 30.0)), len(ia)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('spec')
    ap.add_argument('runs', nargs='+')
    ap.add_argument('--ref', default='N')
    ap.add_argument('--repeats', default='N,N-2')
    a = ap.parse_args()
    out = os.path.join(T, 'runs', 'D5', 'reports', a.spec)
    tab = os.path.join(out, 'tables')
    os.makedirs(tab, exist_ok=True)
    pairs = [r.split('=', 1) for r in a.runs]
    dirs = {l: p for l, p in pairs}
    refdir = dirs[a.ref]
    reps = [dirs[r] for r in a.repeats.split(',') if r in dirs]
    repwalls = []
    for l, p in pairs:
        subprocess.run([sys.executable, os.path.join(T, 'tools', 'refine_report.py'), 'table', '%s=%s' % (l, p),
                        '--md', os.path.join(tab, l + '.md'), '--json', os.path.join(tab, l + '.json')],
                       check=True, stdout=subprocess.DEVNULL)
    subprocess.run([sys.executable, os.path.join(T, 'tools', 'refine_report.py'), 'compare']
                   + ['%s=%s' % (l, p) for l, p in pairs] + ['--from-iter', '4',
                      '--md', os.path.join(out, 'compare.md'), '--json', os.path.join(out, 'compare.json')],
                   check=True, stdout=subprocess.DEVNULL)
    subprocess.run([sys.executable, os.path.join(T, 'tools', 'refine_report.py'), 'fsc']
                   + ['%s=%s' % (l, p) for l, p in pairs] + ['--svg', os.path.join(out, 'fsc.svg'),
                      '--diff', '--title', 'D5 %s: corrected FSC' % a.spec,
                      '--md', os.path.join(out, 'fsc.md')], check=True, stdout=subprocess.DEVNULL)

    rows = []
    for l, p in pairs:
        rr = run_rows(l, tab)
        if l in a.repeats.split(','):
            repwalls.append(rr['wall_own_s'])
        m = fsc_metrics(p + '/run')
        g = fsc_gate(refdir + '/run', p + '/run')
        nmed = nsig_median(p)
        w, w30, nmatch = w10(p, refdir, SYM[a.spec])
        rows.append(dict(run=l, **rr, fsc0143=round(m['masked_0143'], 3), fsc05=round(m['masked_05'], 3),
                         d0143=round(g['delta_0143'], 4), d05=round(g['delta_05'], 4),
                         dmean=round(g['delta_mean_fsc'], 4), gate010=g['pass_010'], strict=g['pass_strict'],
                         med_nsig_it4_10=round(nmed, 1), W10=round(w, 4), W30=round(w30, 4), w10_n=nmatch,
                         harness=None))
    meanrep = float(np.mean(repwalls)) if repwalls else float('nan')
    for r in rows:
        r['pct_vs_rep_mean'] = round(100.0 * (r['wall_own_s'] - meanrep) / meanrep, 2)
        r['saving_s'] = round(meanrep - r['wall_own_s'], 1)
    json.dump(dict(spec=a.spec, ref=a.ref, rep_mean_wall=meanrep, rows=rows),
              open(os.path.join(out, 'summary.json'), 'w'), indent=1)

    hdr = ('| run | updates | schedule | wall_own_s | vs mean(%s) %% | fsc0143 | fsc05 | d0143 | d05 | '
           'gate 0.10 | strict | med nsig it4-10 | W10 |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|\n' % a.repeats)
    body = ''.join('| %s | %d | %s | %.1f | %+.1f%% | %.3f | %.3f | %+.4f | %+.4f | %s | %s | %.1f | %.1f%% |\n'
                   % (r['run'], r['updates'], r['schedule'], r['wall_own_s'], r['pct_vs_rep_mean'],
                      r['fsc0143'], r['fsc05'], r['d0143'], r['d05'],
                      'PASS' if r['gate010'] else 'FAIL', 'PASS' if r['strict'] else 'FAIL',
                      r['med_nsig_it4_10'], 100 * r['W10']) for r in rows)
    open(os.path.join(out, 'report.md'), 'w').write('# D5 %s — gate vs %s, median repeat wall %.1f s\n\n%s%s'
                                                    % (a.spec.upper(), a.ref, meanrep, hdr, body))
    print(hdr + body)


if __name__ == '__main__':
    main()
