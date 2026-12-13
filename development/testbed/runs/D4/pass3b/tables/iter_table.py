#!/usr/bin/env python3
"""Per-iteration table for D4 trunk/fork runs: iteration, FSC resolution, healpix order, wall.
- FSC resolution: RELION's gold-standard auto-refine resolution after that iteration ('Auto-refine: Resolution=',
  harness inventory field log_resolution_A); for the last refinement iteration (not followed by another
  'Auto-refine' block) the model's rlnCurrentResolution (model_resolution_A) is shown instead, marked *.
- Healpix order: sampling of that iteration (run_itNNN_sampling.star via inventory).
- Wall: mtime difference of consecutive run_itNNN_optimiser.star (end of iteration N minus end of N-1);
  final joined iteration: run_optimiser.star minus the last run_itNNN_optimiser.star.
  First continued iteration of a fork includes process start-up and restart reading (marked +).
  Fork iterations <= 3 are the trunk's (shared prefix).
Usage: iter_table.py CAMPAIGN_DIR TRUNK_NAME RUN_NAME..."""
import json, os, sys, glob, re
def mt(run):
    t = {int(re.search(r'_it(\d{3})_', f).group(1)): os.path.getmtime(f) for f in glob.glob(run + '/run_it[0-9][0-9][0-9]_optimiser.star')}
    return t, os.path.getmtime(run + '/run_optimiser.star')
def traj(d): return {int(r['iter']): r for r in json.load(open(d + '/inventory/trajectory.json'))}
def fmt(x, nd=2): return '—' if x is None else (('%.' + str(nd) + 'f') % x if isinstance(x, (int, float)) else str(x))
def table(d, trunk, ck=3):
    T = traj(d); tt, tf = mt(d + '/run')
    T0, (t0, _) = (traj(trunk), mt(trunk + '/run')) if trunk else (None, (None, None))
    its = sorted(i for i in T if i >= 1); last = max(its)
    rows = ['| iteration | FSC resolution (Å) | healpix order | wall (s) | from |', '|---|---|---|---|---|']
    tot = 0.0
    for i in its:
        shared = trunk is not None and i <= ck
        R = T0[i] if shared else T[i]; tm = t0 if shared else tt
        res = R.get('log_resolution_A'); star = ''
        if res is None: res, star = R.get('model_resolution_A'), '*'
        w = tm[i] - tm[i - 1] if (i in tm and i - 1 in tm) else None
        mark = ' +' if (trunk is not None and i == ck + 1) else ''
        if w is not None: tot += w
        rows.append('| %d | %s%s | %s | %s%s | %s |' % (i, fmt(res), star, R.get('healpix_order', '—'), fmt(w, 1), mark, 'trunk' if shared else 'this run'))
    wf = tf - tt[last]; tot += wf
    rows.append('| final (joined) | — | — | %.1f | this run |' % wf)
    rows.append('| **sum** | | | **%.1f** | |' % tot)
    return rows
if __name__ == '__main__':
    base, tn = sys.argv[1], sys.argv[2]
    print('# Per-iteration tables — ' + base + '\n\n```\n' + __doc__ + '```\n')
    for n in sys.argv[3:]:
        print('## ' + n + '\n'); print('\n'.join(table(base + '/' + n, None if n == tn else base + '/' + tn))); print()
