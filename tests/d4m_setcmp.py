#!/usr/bin/env python3
"""D4 mover --continue check: per update k, compare the mover sets (particles with rlnD4MoverStreak >= 1 in
run_itk_data.star, keyed by rlnImageName) and the D4M log lines of two runs.
Usage: d4m_setcmp.py RUN_A_DIR RUN_A_LOG RUN_B_DIR RUN_B_LOG FIRST_IT"""
import sys, os, re


def table(p):
    L = open(p).read().split('\n'); i = L.index('data_particles'); cols = []; rows = []
    for l in L[i:]:
        if l.startswith('_rln'): cols.append(l.split()[0]); continue
        if cols and l.strip() and not l.startswith('loop_'): rows.append(l.split())
    return cols, rows


def movers(p):
    c, r = table(p); ks, kn, kp = c.index('_rlnD4MoverStreak'), c.index('_rlnImageName'), c.index('_rlnD4MoverPrevAngleChange')
    return {x[kn]: int(x[ks]) for x in r if int(x[ks]) >= 1}, {x[kn]: float(x[kp]) for x in r}


def dlines(log):
    return {int(m.group(1)): m.group(0).split(' mover_time_share')[0] for m in
            re.finditer(r'D4M iter=(\d+) movers=.*', open(log, errors='replace').read())}


ra, la, rb, lb, k0 = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5])
da, db = dlines(la), dlines(lb)
print('| it | A log | B log | A movers | B movers | common | A only | B only | streak equal on common | max abs prev change diff | prev change differs (>1e-3 deg) |')
print('|---|---|---|---|---|---|---|---|---|---|---|')
k = k0
while True:
    fa, fb = os.path.join(ra, f'run_it{k:03d}_data.star'), os.path.join(rb, f'run_it{k:03d}_data.star')
    if not (os.path.exists(fa) and os.path.exists(fb)): break
    (ma, pa), (mb, pb) = movers(fa), movers(fb)
    com = set(ma) & set(mb)
    dif = [abs(pa[n] - pb[n]) for n in pa]
    print(f'| {k} | `{da.get(k, "-")}` | `{db.get(k, "-")}` | {len(ma)} | {len(mb)} | {len(com)} | {len(set(ma) - set(mb))} | '
          f'{len(set(mb) - set(ma))} | {all(ma[n] == mb[n] for n in com)} | {max(dif):.4g} | {sum(d > 1e-3 for d in dif)} |')
    k += 1
