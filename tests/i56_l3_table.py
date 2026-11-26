#!/usr/bin/env python3
"""Tabulate the I56 2x2 L3 campaign. Usage: i56_l3_table.py CAMPAIGN_DIR > table.md
Per run: wall, E-step summed over the logged per-iteration timing tables split by healpix order (global 2-3, local >=4),
cgroup cpu.stat deltas, per-rank CPU (cores = (utime+stime)/wall), A2_STATS fallbacks, peak GPU memory."""
import json, re, sys, statistics
from pathlib import Path
C = Path(sys.argv[1])
def stat(p): return {l.split()[0]: int(l.split()[1]) for l in open(p) if l.strip()}
rows = []
for D in sorted(p for p in C.iterdir() if (p / 'run.log').exists() and (p / 'cpustat_after.txt').exists()):
    log = open(D / 'run.log', errors='replace').read().replace('\r', '\n').split('\n')
    wall = float(next(l.split()[1] for l in log if l.startswith('WALL_SECONDS')))
    traj = {r['iter']: r['healpix_order'] for r in json.load(open(D / 'inventory/trajectory.json'))}
    it = None; eg = el = 0.0; nE = 0; per = []
    for l in log:
        m = re.match(r'\s*Expectation iteration (\d+)', l)
        if m: it = int(m.group(1)); continue
        m = re.match(r'expectation\s+:\s+([\d.]+) sec', l)
        if m and it is not None:
            e = float(m.group(1)); o = traj.get(it); per.append((it, o, e)); nE += 1
            if o is not None and o <= 3: eg += e
            else: el += e
            it = None
    b, a = stat(D / 'cpustat_before.txt'), stat(D / 'cpustat_after.txt')
    d = {k: a[k] - b[k] for k in ('nr_periods', 'nr_throttled', 'throttled_usec', 'usage_usec') if k in a}
    ranks = {}
    for f in (D / 'ranks').glob('rank*.json'):
        j = json.load(open(f)); ranks[j['rank']] = j
    fb = [re.search(r'fallback\{([^}]*)\}', l).group(1) for l in log if l.startswith('A2_STATS')]
    fbsum = {}
    for s in fb:
        for kv in s.split():
            k, v = kv.split('='); fbsum[k] = fbsum.get(k, 0) + int(v)
    a2 = [l for l in log if l.startswith('A2_STATS')]
    full_fb = sum(int(re.search(r'particles_full_fallback=(\d+)', l).group(1)) for l in a2)
    batched = sum(int(re.search(r'particles_batched=(\d+)', l).group(1)) for l in a2)
    mem = [int(x.split(',')[1].split()[0]) for x in open(D / 'gpumon.csv') if x.count(',') >= 3 and 'MiB' in x]
    i56 = any(l.startswith('I56: RELION_PREP_PRIORITY=1') for l in log)
    sched = ''.join(str(traj[k]) for k in sorted(traj) if k >= 1)
    rows.append(dict(name=D.name, wall=wall, eg=eg, el=el, nE=nE, per=per, d=d, ranks=ranks, fb=fbsum, full_fb=full_fb,
                     batched=batched, nA2=len(a2), mem=max(mem) if mem else None, i56=i56, sched=sched,
                     env=open(D / 'arm_env.txt').read().strip()))
print('| run | env | I56 msg | schedule | wall s | E global (o2-3) s | E local (o>=4) s | E tables | throttled_usec Δ | nr_throttled/nr_periods Δ | usage s Δ (container) | CPU cores leader/f1/f2 | A2 fallbacks (sum both followers) | full_fallback / batched | peak GPU MiB |')
print('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|')
for r in rows:
    rk = '/'.join(f"{r['ranks'][k]['cpu_util_cores']:.2f}" if k in r['ranks'] else '?' for k in ('0', '1', '2'))
    fbs = ' '.join(f'{k}={v}' for k, v in r['fb'].items() if v) or 'all 0'
    print(f"| {r['name']} | {r['env']} | {'yes' if r['i56'] else 'no'} | {r['sched']} | {r['wall']:.1f} | {r['eg']:.1f} | {r['el']:.1f} | {r['nE']} | "
          f"{r['d'].get('throttled_usec', 0)} | {r['d'].get('nr_throttled', 0)}/{r['d'].get('nr_periods', 0)} | {r['d'].get('usage_usec', 0) / 1e6:.0f} | "
          f"{rk} | {fbs} ({r['nA2']} A2_STATS) | {r['full_fb']} / {r['batched']} | {r['mem']} |")
cells = {}
for r in rows: cells.setdefault(r['name'].rsplit('-r', 1)[0], []).append(r)
print('\n| cell | n | wall mean (r1, r2) | spread % | E global mean | E local mean | Δwall vs j4off % | ΔEglob % | ΔEloc % |')
print('|---|---|---|---|---|---|---|---|---|')
base = cells.get('j4off')
mean = lambda xs: statistics.mean(xs)
for c, rs in cells.items():
    w = [r['wall'] for r in rs]; g = [r['eg'] for r in rs]; l = [r['el'] for r in rs]
    sp = 100 * (max(w) - min(w)) / mean(w)
    if base:
        bw, bg, bl = mean([r['wall'] for r in base]), mean([r['eg'] for r in base]), mean([r['el'] for r in base])
        dl = f"{100*(mean(w)/bw-1):+.2f} | {100*(mean(g)/bg-1):+.2f} | {100*(mean(l)/bl-1):+.2f}"
    else: dl = '- | - | -'
    print(f"| {c} | {len(rs)} | {mean(w):.1f} ({', '.join(f'{x:.1f}' for x in w)}) | {sp:.2f} | {mean(g):.1f} | {mean(l):.1f} | {dl} |")
print('\nPer-iteration E-step (s), iteration:order=E')
for r in rows:
    print(f"- {r['name']}: " + ' '.join(f'{i}:{o}={e:.1f}' for i, o, e in r['per']))
