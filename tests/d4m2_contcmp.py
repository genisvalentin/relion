#!/usr/bin/env python3
"""D4 mover M2: compare an uninterrupted run (A) with a --continue run (B) over B's iterations.
Usage: d4m2_contcmp.py A_DIR B_DIR   (each DIR holds run.log and run/run_itNNN_data.star)
Per iteration present in both: D4M2 log line (mixed, movers, pdfdir_dropped), D4M2 frozen lines per half (pdf_sum, pdf_fnv,
grid_fnv, order, steps, perturbation), the mover set (rlnD4MoverStreak==1, by rlnImageName), and pose agreement
(rot/tilt/psi/origin strings) for movers and for all particles."""
import sys, re, os, glob


def table(p):
    lines = open(p).read().split('\n'); i = 0
    while not lines[i].startswith('data_particles'): i += 1
    cols = []; rows = []
    for l in lines[i:]:
        if l.startswith('_rln'): cols.append(l.split()[0]); continue
        if cols and l.strip() and not l.startswith('loop_') and not l.startswith('#'): rows.append(l.split())
    return cols, rows


def logs(path):
    m2, fr = {}, {}
    for l in open(path, errors='replace'):
        m = re.match(r'\s*D4M2 iter=(\d+) mixed=(\d+) movers=(\d+) .* pdfdir_dropped=(\d+) pdfdir_dropped_w=([\d.]+)', l)
        if m: m2[int(m.group(1))] = (int(m.group(2)), int(m.group(3)), int(m.group(4)), m.group(5))
        m = re.match(r'\s*D4M2 frozen iter=(\d+) mixed=\d+ half=(\d+) (.*)$', l)
        if m: fr[(int(m.group(1)), int(m.group(2)))] = m.group(3).strip()
    return m2, fr


A, B = sys.argv[1], sys.argv[2]
ma, fa = logs(os.path.join(A, 'run.log')); mb, fb = logs(os.path.join(B, 'run.log'))
ranb = {int(m.group(1)) for m in re.finditer(r'Expectation iteration (\d+)', open(os.path.join(B, 'run.log'), errors='replace').read())}
itsb = sorted(int(re.search(r'_it(\d+)_data', p).group(1)) for p in glob.glob(os.path.join(B, 'run', 'run_it*_data.star')))
bad = 0
pose = ['_rlnAngleRot', '_rlnAngleTilt', '_rlnAnglePsi', '_rlnOriginXAngst', '_rlnOriginYAngst']
for it in itsb:
    pa = os.path.join(A, 'run', 'run_it%03d_data.star' % it)
    if not os.path.exists(pa) or it not in ranb: continue   # only updates B actually ran
    ca, ra = table(pa); cb, rb = table(os.path.join(B, 'run', 'run_it%03d_data.star' % it))
    ia = {r[ca.index('_rlnImageName')]: r for r in ra}; ib = {r[cb.index('_rlnImageName')]: r for r in rb}
    sa = {k for k, r in ia.items() if '_rlnD4MoverStreak' in ca and int(r[ca.index('_rlnD4MoverStreak')]) == 1}
    sb = {k for k, r in ib.items() if '_rlnD4MoverStreak' in cb and int(r[cb.index('_rlnD4MoverStreak')]) == 1}
    pd_all = sum(1 for k in ia if any(ia[k][ca.index(c)] != ib[k][cb.index(c)] for c in pose))
    pd_mov = sum(1 for k in sa & sb if any(ia[k][ca.index(c)] != ib[k][cb.index(c)] for c in pose))
    s = f"it{it:03d} movers A={len(sa)} B={len(sb)} same_set={sa == sb} pose_diff movers={pd_mov}/{len(sa & sb)} all={pd_all}/{len(ia)}"
    if it in ma or it in mb:
        s += f" | log A={ma.get(it)} B={mb.get(it)} equal={ma.get(it, (None,))[:3] == mb.get(it, (None,))[:3]}"
        if ma.get(it, (None,))[:3] != mb.get(it, (None,))[:3]: bad += 1
    for h in (1, 2):
        if (it, h) in fa or (it, h) in fb:
            eq = fa.get((it, h)) == fb.get((it, h))
            s += f"\n    frozen half{h} identical={eq}: {fb.get((it, h))}"
            if not eq: bad += 1; s += f"\n      A: {fa.get((it, h))}"
    if sa != sb: bad += 1
    print(s)
print('MISMATCHES', bad)
