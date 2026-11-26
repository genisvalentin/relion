#!/usr/bin/env python3
"""D4 mover trajectory check on an auto-refine run written with RELION_D4_MOVER=1.
For every update k with a 'D4M iter=k' log line and data.star files for k-1 and k:
  thr(k)      = FACTOR * 360 / (6 * 2^(order(k) + adaptive))       (order from run_itk_sampling.star)
  uncapped(k) = #{prev(k-1) > thr and prev(k-1) >= 0 and streak(k-1) < CAP}, capped(k) = #{... and streak >= CAP}
  logged movers + oversize must equal uncapped (oversize = size-guard fallbacks), logged capped must equal capped;
  per particle: streak(k) == streak(k-1)+1 if it was a mover else 0 (only checked when oversize == 0);
  mean prev(k) must equal RELION's logged 'Changes in angles' of update k (same statistic, per particle).
Iterations whose k-1 data.star has no D4M columns (fork start) give 'unknown' history = no movers.
Usage: d4m_traj_check.py RUN_DIR RUN_LOG [FACTOR=6] [CAP=2]"""
import sys, os, re


def table(p):
    L = open(p).read().split('\n'); i = L.index('data_particles'); cols = []; rows = []
    for l in L[i:]:
        if l.startswith('_rln'): cols.append(l.split()[0]); continue
        if cols and l.strip() and not l.startswith('loop_'): rows.append(l.split())
    return cols, rows


def hist(p):
    c, r = table(p)
    if '_rlnD4MoverStreak' not in c: return None
    ks, kp, kn = c.index('_rlnD4MoverStreak'), c.index('_rlnD4MoverPrevAngleChange'), c.index('_rlnImageName')
    return {x[kn]: (float(x[kp]), int(x[ks])) for x in r}


def sval(p, lab):
    for l in open(p):
        if l.split()[:1] == [lab]: return l.split()[1]


run, log = sys.argv[1], sys.argv[2]
F = float(sys.argv[3]) if len(sys.argv) > 3 else 6.; CAP = int(sys.argv[4]) if len(sys.argv) > 4 else 2
txt = open(log, errors='replace').read()
D = {int(m.group(1)): m for m in re.finditer(r'D4M iter=(\d+) movers=(\d+) \(([\d.]+)%\) capped=(\d+) eligible=(\d+)(?: oversize=(\d+))?', txt)}
chg = {}
for m in re.finditer(r'Auto-refine: Iteration= (\d+)', txt):
    pass
# 'Changes in angles' printed after the 'Auto-refine: Iteration= k' banner is the statistic of update k-1
it = None
for l in txt.split('\n'):
    m = re.search(r'Auto-refine: Iteration= (\d+)', l)
    if m: it = int(m.group(1)); continue
    m = re.search(r'Changes in angles= ([\d.eE+-]+) degrees', l)
    if m and it is not None: chg[it - 1] = float(m.group(1))
print('| it | order | thr | eligible | log movers | log oversize | log capped | predicted uncapped | predicted capped | streak rule | mean prev(k) | logged change(k) | ok |')
print('|---|---|---|---|---|---|---|---|---|---|---|---|---|')
bad = 0
for k in sorted(D):
    fp, fk = os.path.join(run, f'run_it{k-1:03d}_data.star'), os.path.join(run, f'run_it{k:03d}_data.star')
    fs = os.path.join(run, f'run_it{k:03d}_sampling.star'); fo = os.path.join(run, f'run_it{k:03d}_optimiser.star')
    if not (os.path.exists(fp) and os.path.exists(fk) and os.path.exists(fs)): continue
    hp, hk = hist(fp), hist(fk)
    if hk is None: continue
    order = int(sval(fs, '_rlnHealpixOrder')); ad = int(sval(fo, '_rlnAdaptiveOversampleOrder'))
    thr = F * 360. / (6 * 2 ** (order + ad))
    m = D[k]; mov, cap_, elig, ovs = int(m.group(2)), int(m.group(4)), int(m.group(5)), int(m.group(6) or 0)
    if hp is None or elig == 0:
        pu = pc = 0; srule = 'n/a'
        if elig == 0: srule = 'all 0' if all(v[1] == 0 for v in hk.values()) else 'NONZERO'
    else:
        pu = sum(1 for n, (p, s) in hp.items() if p >= 0 and p > thr and s < CAP)
        pc = sum(1 for n, (p, s) in hp.items() if p >= 0 and p > thr and s >= CAP)
        if ovs == 0:
            okc = all(hk[n][1] == ((s + 1) if (p >= 0 and p > thr and s < CAP) else 0) for n, (p, s) in hp.items())
            srule = 'holds' if okc else 'VIOLATED'
        else:
            srule = 'skipped (oversize)'
    mean = sum(v[0] for v in hk.values()) / len(hk)
    ok = (elig == 0 or (mov + ovs == pu and cap_ == pc)) and srule in ('holds', 'n/a', 'all 0', 'skipped (oversize)') and \
        (k not in chg or abs(mean - chg[k]) <= 1e-4 * max(1., chg[k]))
    bad += not ok
    print(f'| {k} | {order} | {thr:.4g} | {elig} | {mov} | {ovs} | {cap_} | {pu} | {pc} | {srule} | {mean:.6g} | {chg.get(k, float("nan")):.6g} | {"yes" if ok else "NO"} |')
print(f'\nmismatching updates: {bad}')
