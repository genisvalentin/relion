#!/usr/bin/env python3
"""D4 mover M2 trajectory check.
Usage: d4m2_check.py RUN_DIR(prefix dir containing run_itNNN_*) RUN_LOG [--factor 6] [--json out.json]

For every iteration with a data.star it recomputes the M2 mover set of that update from the previous iteration's
data.star (rlnD4MoverPrevAngleChange > FACTOR x fine step of the update's own grid; fine = 360/(6*2^(order+ao)) from
run_itNNN_sampling.star / optimiser) and compares it with the update's rlnD4MoverStreak==1 set (by rlnImageName).
Mixed updates are k, k+1 with k = rlnD4Mover2StartIter of the last optimiser file; every other update must have no
movers. Also checks the D4M2 log lines (iter, mixed index, mover count, pdfdir_dropped == movers, dropped weight ~
movers) and that no D4M2 line exists outside k, k+1."""
import sys, re, glob, os, json, argparse


def star_table(path, block):
    lines = open(path).read().split('\n')
    i = 0
    while i < len(lines) and not lines[i].strip().startswith('data_' + block):
        i += 1
    if i == len(lines):
        return None, None
    cols, rows, list_vals = [], [], {}
    j = i + 1
    is_loop = False
    while j < len(lines):
        l = lines[j].strip()
        if l.startswith('data_'):
            break
        if l.startswith('loop_'):
            is_loop = True
        elif l.startswith('_rln'):
            parts = l.split()
            cols.append(parts[0])
            if not is_loop and len(parts) > 1:
                list_vals[parts[0]] = parts[1]
        elif is_loop and l and not l.startswith('#'):
            rows.append(l.split())
        j += 1
    if not is_loop:
        return list_vals, None
    return cols, rows


def general(path, block):
    v, _ = star_table(path, block)
    return v


ap = argparse.ArgumentParser()
ap.add_argument('rundir'); ap.add_argument('log')
ap.add_argument('--factor', type=float, default=6.)
ap.add_argument('--json', default='')
a = ap.parse_args()

its = sorted(int(re.search(r'_it(\d+)_data.star', p).group(1)) for p in glob.glob(os.path.join(a.rundir, 'run_it*_data.star')))
opt_last = os.path.join(a.rundir, 'run_it%03d_optimiser.star' % its[-1])
og = general(opt_last, 'optimiser_general')
k = int(og.get('_rlnD4Mover2StartIter', '-1'))
ao = int(og['_rlnAdaptiveOversampleOrder'])
loglines = {}
for l in open(a.log, errors='replace'):
    m = re.match(r'\s*D4M2 iter=(\d+) mixed=(\d+) movers=(\d+) \(([\d.]+)%\) passA_s=([\d.]+) passB_s=([\d.]+) pdfdir_dropped=(\d+) pdfdir_dropped_w=([\d.]+) particles=(\d+)', l)
    if m:
        loglines[int(m.group(1))] = dict(mixed=int(m.group(2)), movers=int(m.group(3)), pct=float(m.group(4)),
                                        passA_s=float(m.group(5)), passB_s=float(m.group(6)), dropped=int(m.group(7)),
                                        dropped_w=float(m.group(8)), particles=int(m.group(9)))


def load(it):
    c, r = star_table(os.path.join(a.rundir, 'run_it%03d_data.star' % it), 'particles')
    ix = {x: c.index(x) for x in c}
    return c, r, ix


out = {'k': k, 'ao': ao, 'updates': {}}
fails = 0
prev = None
for it in its:
    c, r, ix = load(it)
    samp = general(os.path.join(a.rundir, 'run_it%03d_sampling.star' % it), 'sampling_general')
    order = int(samp['_rlnHealpixOrder'])
    fine = 360. / (6 * 2 ** (order + ao))
    thr = a.factor * fine
    rec = {'order': order, 'fine': fine, 'thr': thr}
    if '_rlnD4MoverStreak' in ix:
        got = {row[ix['_rlnImageName']] for row in r if int(row[ix['_rlnD4MoverStreak']]) == 1}
    else:
        got = set()
    rec['movers_file'] = len(got)
    mixed = (k > 0 and it in (k, k + 1))
    if prev is not None and mixed:
        pc, pr, pix = prev
        exp = {row[pix['_rlnImageName']] for row in pr
               if '_rlnD4MoverPrevAngleChange' in pix and float(row[pix['_rlnD4MoverPrevAngleChange']]) >= 0 and
               float(row[pix['_rlnD4MoverPrevAngleChange']]) > thr}
        rec['movers_recomputed'] = len(exp)
        rec['set_equal'] = (exp == got)
        rec['only_recomputed'] = len(exp - got); rec['only_file'] = len(got - exp)
        if exp != got:
            fails += 1
    elif got:
        rec['unexpected_movers'] = len(got); fails += 1
    L = loglines.get(it)
    if mixed:
        if not L:
            rec['log'] = 'MISSING'; fails += 1
        else:
            ok = (L['mixed'] == it - k + 1 and L['movers'] == len(got) and L['dropped'] == L['movers'] and
                  abs(L['dropped_w'] - L['movers']) <= 1e-3 * max(1, L['movers']) and L['particles'] == len(r))
            rec['log'] = L; rec['log_ok'] = ok
            if not ok:
                fails += 1
    elif L:
        rec['log_unexpected'] = L; fails += 1
    out['updates'][it] = rec
    prev = (c, r, ix)
out['fails'] = fails
out['log_iters'] = sorted(loglines)
print(f"k={k} ao={ao} log D4M2 iterations={sorted(loglines)} fails={fails}")
for it, rec in out['updates'].items():
    s = f"it{it:03d} order={rec['order']} thr={rec['thr']:.4g} movers(file)={rec['movers_file']}"
    if 'movers_recomputed' in rec:
        s += f" recomputed={rec['movers_recomputed']} equal={rec['set_equal']}"
    if 'log' in rec and isinstance(rec['log'], dict):
        L = rec['log']
        s += f" | log mixed={L['mixed']} movers={L['movers']} ({L['pct']}%) dropped={L['dropped']} w={L['dropped_w']} passA_s={L['passA_s']} passB_s={L['passB_s']} ok={rec['log_ok']}"
    for kk in ('unexpected_movers', 'log_unexpected'):
        if kk in rec:
            s += f" {kk}={rec[kk]}"
    print(s)
if a.json:
    json.dump(out, open(a.json, 'w'), indent=1, default=str)
sys.exit(1 if fails else 0)
