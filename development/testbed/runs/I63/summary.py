#!/usr/bin/env python3
"""I63: compact attribution tables for the vault note, from a census campaign (report.py has the full tables).

usage: summary.py CAMPAIGN_DIR [--json OUT.json]

Tables (one column per quantity): replay points; C-arm critical path; per-follower worker time by stage group
(thread-summed seconds, not wall); P-arm memory peaks; T-arm GPU busy union per follower loop.
"""
import collections, json, re, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import report as R  # noqa: E402

camp = Path(sys.argv[1]).resolve()
out = dict(points={})
GROUPS = ['priors', 'other-body subtraction', 'image read/prep/FFT', 'CTF + aberration (image)', 'coarse scoring',
          'fine scoring', 'weighted sums + BP']


def phase(x, it, name):
    return sum(p['wall'] for p in x['phase'] if p['it'] == it and p['name'] == name)


def notes(x, it, key):
    return [n['text'] for n in x['note'] if n['it'] == it and n['text'].startswith(key + '\t')]


def kv(text):
    return dict(f.split('=', 1) for f in text.split('\t')[1:] if '=' in f)


print('| point | checkpoint | active bodies | HEALPix order | image size | P update s | C update s | T update s |')
print('|---|---|---:|---:|---:|---:|---:|---:|')
crit, grp, mem, trc = [], [], [], []
for point, it in R.POINT_ITER.items():
    dP, dC, dT = (camp / f'{point}-{a}' for a in 'PCT')
    if not (dC / 'census').exists():
        continue
    C = R.read_census(dC)
    r0 = C[0]
    bs = [kv(t) for t in notes(r0, it, 'body_state')]
    active = sum(1 for b in bs if b['fixed'] == '0')
    es = kv(notes(r0, it, 'estep')[0])
    w = {a: R.update_wall(d, point) if d.exists() else None for a, d in zip('PCT', (dP, dC, dT))}
    print(f"| {point} | it{R.START_CKPT[point]:03d} | {active} | {es['healpix_order']} | {es['current_size']} | "
          + ' | '.join('%.1f' % w[a] if w[a] else '-' for a in 'PCT') + ' |')
    rec = dict(it=it, active=active, order=int(es['healpix_order']), size=int(es['current_size']), wall=w)
    # critical path (C arm): followers 1 and 2
    fol = {r: C[r] for r in (1, 2) if r in C}
    first = [r for r in fol if kv(notes(fol[r], it, 'estep')[0]).get('h10_prev') == '-1']
    second = [r for r in fol if r not in first]
    loops = {r: phase(fol[r], it, 'E: expectationSomeParticles') for r in fol}
    crit.append((point, phase(r0, it, 'run: iterate()'), phase(r0, it, 'it: expectation()'),
                 max(phase(fol[r], it, 'E: expectationSetup') for r in fol),
                 loops[first[0]] if first else 0., phase(fol[second[0]], it, 'E: H10 wait for GPU turn') if second else 0.,
                 loops[second[0]] if second else 0., phase(r0, it, 'fsc: leader solvent-corrected FSC (total)'),
                 phase(r0, it, 'it: maximization()'), first[0] if first else '-'))
    rec['critical'] = dict(zip(['iterate', 'expectation', 'setup', 'loop_first', 'h10_wait', 'loop_second', 'leader_fsc',
                                'maximization', 'first_rank'], crit[-1][1:]))
    # worker time by group
    rec['groups'] = {}
    for r, x in fol.items():
        g = collections.Counter()
        for s in x['stage']:
            if s['it'] == it and s['name'] in R.CAT:
                g[R.group_of(R.CAT[s['name']])] += s['wall']
        tot = sum(g.values())
        grp.append((point, r, loops[r], tot, [g[k] for k in GROUPS]))
        rec['groups'][r] = dict(loop=loops[r], total=tot, **{k: g[k] for k in GROUPS})
    # memory (P arm)
    m = R.memmon(dP)
    if m:
        mem.append((point, m))
        rec['memory_P'] = m
    # trace (T arm)
    for r in (1, 2):
        js = dT / f'trace/census_r{r}.json'
        if js.exists():
            t = json.loads(js.read_text())['iterations'][0]
            ks = sorted(t['kernels'], key=lambda k: -k['share_s'])[:3]
            trc.append((point, r, t['loop_s'], t['busy_union_s'], ks))
            rec.setdefault('trace', {})[r] = dict(loop=t['loop_s'], busy=t['busy_union_s'],
                                                  top=[(k['name'], k['share_s']) for k in ks])
    out['points'][point] = rec

print('\n| point | iterate s | expectation s | follower set-up s | first loop s | second follower H10 wait s | second loop s | leader solvent FSC s | maximization s |')
print('|---|---:|---:|---:|---:|---:|---:|---:|---:|')
for c in crit:
    print('| %s | %.1f | %.1f | %.1f | %.1f (r%s) | %.1f | %.1f | %.1f | %.1f |' % (c[0], c[1], c[2], c[3], c[4], c[9], c[5], c[6], c[7], c[8]))

print('\n| point | follower | loop wall s | worker total s | ' + ' | '.join(GROUPS) + ' |')
print('|---|---:|---:|---:|' + '---:|' * len(GROUPS))
for p, r, lw, tot, v in grp:
    print(f'| {p} | {r} | {lw:.1f} | {tot:.1f} | ' + ' | '.join('%.1f (%.0f%%)' % (a, 100 * a / tot) for a in v) + ' |')

print('\n| point | rank 0 host VmHWM MiB | rank 1 host / GPU MiB | rank 2 host / GPU MiB | device used peak MiB | cgroup peak MiB |')
print('|---|---:|---:|---:|---:|---:|')
for p, m in mem:
    rk = m['ranks']
    print(f"| {p} | {rk[0]['hwm']:.0f} | {rk[1]['hwm']:.0f} / {rk[1]['gpu']:.0f} | {rk[2]['hwm']:.0f} / {rk[2]['gpu']:.0f} | "
          f"{m['dev_used_peak']:.0f} | {m['cgroup_peak']:.0f} |")

print('\n| point | follower | traced loop s | GPU kernel+copy union s | busy % | top shares (s) |')
print('|---|---:|---:|---:|---:|---|')
for p, r, lw, b, ks in trc:
    print(f'| {p} | {r} | {lw:.1f} | {b:.1f} | {100 * b / lw:.0f} | ' +
          ', '.join('%s %.1f' % (re.sub(r'<.*', '', k['name'])[:28], k['share_s']) for k in ks) + ' |')

if '--json' in sys.argv:
    Path(sys.argv[sys.argv.index('--json') + 1]).write_text(json.dumps(out, indent=1, default=str))
