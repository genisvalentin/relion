#!/usr/bin/env python3
"""I63 census report: report.py CAMPAIGN_DIR [--md OUT.md] [--json OUT.json] [--trace]

Reads every <point>-<arm> run of runs/I63/census.py: exit receipts, update wall from the run's own optimiser STAR
mtimes (start = checkpoint rewritten at start-up, end = the update's checkpoint or the final unnumbered STAR),
C-arm census tables (i63_rank*.tsv), memmon/runmon samples and (--trace) T-arm nsys SQLite exports through
trace_census.py. Prints Markdown tables; interpretation belongs in the experiment note.
Times from the C arm are worker-thread totals (summed over threads) unless labelled wall.
"""
import collections, csv, json, os, re, subprocess, sys
from pathlib import Path

T = Path('/opt/relion-opt-tools/testbed')
POINT_ITER = {'U1': 1, 'U7': 7, 'U12': 12, 'J14': 14}
START_CKPT = {'U1': 0, 'U7': 6, 'U12': 11, 'J14': 13}
NBODY = 3
CAT = collections.OrderedDict([
    ('ft: nonZeroPrior (orientation prior)', 'priors'),
    ('ft: readData', 'image read'),
    ('ft: mask/normalise/FFT', 'image mask/normalise/FFT'),
    ('ft: powerClass', 'image power spectrum'),
    ('ft: CTF', 'CTF'),
    ('ft: rest (beamtilt/window/...)', 'image rest (aberration/MTF/window)'),
    ('ft: sub other-body projection', 'sub: other-body projection'),
    ('ft: sub shift + sum', 'sub: shift + sum'),
    ('ft: sub CTF/aberration/MTF', 'sub: CTF/aberration/MTF'),
    ('ft: sub unmasked subtract', 'sub: unmasked subtract'),
    ('ft: sub mask iFFT/mask/FFT pair', 'sub: mask iFFT/mask/FFT pair'),
    ('ft: sub masked subtract + residual shifts', 'sub: masked subtract + residual shifts'),
    ('getAllSquaredDifferencesCoarse', 'coarse diff2'),
    ('convertToWeights(coarse)', 'coarse weights'),
    ('fine projection setup + alloc', 'fine setup'),
    ('getAllSquaredDifferencesFine', 'fine diff2'),
    ('convertToWeights(fine)', 'fine weights'),
    ('sws: precalculateShiftedImages', 'wsum: shifted images'),
    ('sws: init (wsum arrays)', 'wsum: init'),
    ('sws: collect2 + setMetadata', 'wsum: collect2 + metadata'),
    ('sws: host prep (trans/Fimg/ctf/minvsig)', 'wsum: host prep'),
    ('sws: eulers + sorted_weights', 'wsum: eulers + sorted weights'),
    ('sws: wavg+BP launch + sync', 'wsum: wavg + BP (launch + sync)'),
    ('sws: post loops (sigma2/scale)', 'wsum: post loops'),
    ('sws: dLL logsigma2', 'wsum: dLL'),
    ('sws: critical section (incl. wait)', 'wsum: critical section'),
])
GROUP = {'priors': 'priors', 'image read': 'image read/prep/FFT', 'image mask/normalise/FFT': 'image read/prep/FFT',
         'image power spectrum': 'image read/prep/FFT', 'CTF': 'CTF + aberration (image)',
         'image rest (aberration/MTF/window)': 'CTF + aberration (image)',
         'coarse diff2': 'coarse scoring', 'coarse weights': 'coarse scoring', 'fine setup': 'fine scoring',
         'fine diff2': 'fine scoring', 'fine weights': 'fine scoring'}
PARENTS = {'getFourierTransformsAndCtfs', 'storeWeightedSums', 'accDoExpectationOneParticle(total)'}


def group_of(cat):
    if cat.startswith('sub:'):
        return 'other-body subtraction'
    if cat.startswith('wsum:'):
        return 'weighted sums + BP'
    return GROUP.get(cat, cat)


def read_census(d):
    ranks = {}
    for f in sorted((d / 'census').glob('i63_rank*_pid*.tsv')):
        r = int(f.name.split('_')[1][4:])
        x = dict(head={}, stage=[], count=[], phase=[], note=[])
        for line in f.read_text().splitlines():
            if line.startswith('#I63_CENSUS'):
                x['head'] = dict(kv.split('=', 1) for kv in line.split('\t')[1:])
                continue
            if line.startswith('#'):
                continue
            p = line.split('\t')
            if p[0] == 'stage':
                x['stage'].append(dict(it=int(p[1]), body=int(p[2]), og=int(p[3]), name=p[4], wall=float(p[5]), cpu=float(p[6]), calls=int(p[7])))
            elif p[0] == 'count':
                x['count'].append(dict(it=int(p[1]), body=int(p[2]), og=int(p[3]), name=p[4], v=int(p[5])))
            elif p[0] == 'phase':
                x['phase'].append(dict(it=int(p[1]), body=int(p[2]), name=p[4], wall=float(p[5]), calls=int(p[6])))
            elif p[0] == 'note':
                x['note'].append(dict(it=int(p[1]), body=int(p[2]), t=float(p[3]), text='\t'.join(p[4:])))
        ranks[r] = x
    return ranks


def update_wall(d, point):
    run = d
    a = run / f'run_it{START_CKPT[point]:03d}_optimiser.star'
    b = run / ('run_optimiser.star' if point == 'J14' else f'run_it{POINT_ITER[point]:03d}_optimiser.star')
    if a.exists() and b.exists():
        return b.stat().st_mtime - a.stat().st_mtime
    return None


def memmon(d):
    f = d / 'memmon.csv'
    if not f.exists():
        return {}
    peak = collections.defaultdict(lambda: dict(rss=0., hwm=0., gpu=0., how=set()))
    dev, cg = 0., 0.
    for r in csv.DictReader(f.open()):
        k = int(r['rank'])
        p = peak[k]
        p['rss'] = max(p['rss'], float(r['rss_MiB'])); p['hwm'] = max(p['hwm'], float(r['hwm_MiB']))
        p['gpu'] = max(p['gpu'], float(r['gpu_MiB'])); p['how'].add(r['gpu_match'])
        dev = max(dev, float(r['dev_used_MiB'])); cg = max(cg, float(r['cg_current_MiB']))
    return dict(ranks={k: dict(v, how=sorted(v['how'])) for k, v in peak.items()}, dev_used_peak=dev, cgroup_peak=cg)


def runmon_ok(d):
    f = d / 'runmon.csv'
    if not f.exists():
        return None
    rows = list(csv.DictReader(f.open()))
    return dict(samples=len(rows), ac_all=all(r['ac_online'] == '1' for r in rows),
                cpu_mhz_mean=sum(float(r['cpu_mhz']) for r in rows) / max(len(rows), 1))


def main():
    camp = Path(sys.argv[1]).resolve()
    md_out = sys.argv[sys.argv.index('--md') + 1] if '--md' in sys.argv else None
    js_out = sys.argv[sys.argv.index('--json') + 1] if '--json' in sys.argv else None
    do_trace = '--trace' in sys.argv
    R = dict(campaign=str(camp), points={})
    L = []
    for point in POINT_ITER:
        it = POINT_ITER[point]
        P = dict()
        for arm in 'PCTH':
            d = camp / f'{point}-{arm}'
            if not (d / 'exit.json').exists():
                continue
            ex = json.loads((d / 'exit.json').read_text())
            P[arm] = dict(exit=ex, update_wall=update_wall(d, point), mem=memmon(d), runmon=runmon_ok(d))
            if arm == 'C':
                P[arm]['census'] = read_census(d)
            if arm == 'T' and do_trace:
                P[arm]['trace'] = {}
                for r in (1, 2):
                    db = d / f'trace/prof_r{r}.sqlite'
                    js = d / f'trace/census_r{r}.json'
                    if db.exists() and not js.exists():
                        subprocess.run([sys.executable, str(T / 'runs/I63/trace_census.py'), str(db), str(js)], check=True,
                                       env=dict(os.environ, SQLITE_TMPDIR=str(T / 'runs/tmp')))
                    if js.exists():
                        P[arm]['trace'][r] = json.loads(js.read_text())
        if P:
            R['points'][point] = P
    # ---------------- Markdown ----------------
    L.append('## Update wall (s) and arm receipts\n')
    L.append('| point | P wall | P update | C update | C/P | T update | H update (turns off) | valid P/C/T/H | AC (all samples) |')
    L.append('|---|---:|---:|---:|---:|---:|---:|---|---|')
    for point, P in R['points'].items():
        def g(a, k):
            return P.get(a, {}).get(k)
        pu, cu, tu, hu = g('P', 'update_wall'), g('C', 'update_wall'), g('T', 'update_wall'), g('H', 'update_wall')
        L.append('| %s | %s | %s | %s | %s | %s | %s | %s | %s |' % (
            point, '%.1f' % P['P']['exit']['wall_s'] if 'P' in P else '-', '%.1f' % pu if pu else '-', '%.1f' % cu if cu else '-',
            '%.3f' % (cu / pu) if pu and cu else '-', '%.1f' % tu if tu else '-', '%.1f' % hu if hu else '-',
            '/'.join(str(P[a]['exit'].get('valid')) if a in P else '-' for a in 'PCTH'),
            '/'.join(str(P[a]['runmon']['ac_all']) if a in P and P[a]['runmon'] else '-' for a in 'PCTH')))
    for point, P in R['points'].items():
        if 'C' not in P:
            continue
        it = POINT_ITER[point]
        cen = P['C']['census']
        L.append(f'\n## {point} (C arm): serial phases per rank, wall s (iteration {it}; init = iteration 0)\n')
        names = []
        for r in sorted(cen):
            for ph in cen[r]['phase']:
                if ph['name'] not in names:
                    names.append(ph['name'])
        L.append('| phase | ' + ' | '.join(f'rank {r}' for r in sorted(cen)) + ' |')
        L.append('|---|' + '---:|' * len(cen))
        for n in names:
            vals = []
            for r in sorted(cen):
                tot = collections.defaultdict(float)
                for ph in cen[r]['phase']:
                    if ph['name'] == n:
                        tot[(ph['it'], ph['body'])] += ph['wall']
                s = sum(v for (i, b), v in tot.items() if i == it)
                s0 = sum(v for (i, b), v in tot.items() if i == 0)
                bodies = {b: v for (i, b), v in tot.items() if i == it and b >= 0}
                cell = '%.2f' % s if s else ''
                if s0:
                    cell += ' (init %.2f)' % s0
                if bodies and len(bodies) > 1:
                    cell += ' [' + ', '.join('b%d %.2f' % (b, v) for b, v in sorted(bodies.items())) + ']'
                vals.append(cell)
            if any(vals):
                L.append(f'| {n} | ' + ' | '.join(vals) + ' |')
        # E-step worker stages by body for each follower
        for r in sorted(cen):
            if r == 0:
                continue
            st = [s for s in cen[r]['stage'] if s['it'] == it]
            if not st:
                continue
            loop = sum(ph['wall'] for ph in cen[r]['phase'] if ph['it'] == it and ph['name'] == 'E: expectationSomeParticles')
            L.append(f'\n### {point} follower {r}: particle-loop worker time by stage and body (thread-summed s; loop wall {loop:.1f} s, --j 2)\n')
            bodies = sorted({s['body'] for s in st if s['body'] >= 0})
            L.append('| stage | ' + ' | '.join(f'body {b}' for b in bodies) + ' | total | cpu/wall |')
            L.append('|---|' + '---:|' * (len(bodies) + 2))
            tot_by_group = collections.Counter()
            for raw, cat in CAT.items():
                rows = [s for s in st if s['name'] == raw]
                if not rows:
                    continue
                w = {b: sum(s['wall'] for s in rows if s['body'] == b) for b in bodies}
                cpu = sum(s['cpu'] for s in rows); wall = sum(s['wall'] for s in rows)
                tot_by_group[group_of(cat)] += wall
                L.append(f'| {cat} | ' + ' | '.join('%.2f' % w[b] for b in bodies) + ' | %.2f | %.2f |' % (wall, cpu / wall if wall else 0))
            for raw in ('getFourierTransformsAndCtfs', 'storeWeightedSums'):
                rows = [s for s in st if s['name'] == raw]
                if rows:
                    w = {b: sum(s['wall'] for s in rows if s['body'] == b) for b in bodies}
                    L.append(f'| *(parent) {raw}* | ' + ' | '.join('%.2f' % w[b] for b in bodies) + ' | %.2f | |' % sum(w.values()))
            one = [s for s in st if s['name'] == 'accDoExpectationOneParticle(total)']
            leaf = sum(s['wall'] for s in st if s['name'] in CAT)
            if one:
                tot1 = sum(s['wall'] for s in one)
                L.append(f'\nPer-particle total {tot1:.2f} s over {sum(s["calls"] for s in one)} particles; leaf stages {leaf:.2f} s '
                         f'({100 * leaf / tot1:.1f}%); worker capacity 2 x loop wall = {2 * loop:.1f} s.')
            L.append('\nGroups: ' + ', '.join('%s %.1f s (%.1f%%)' % (k, v, 100 * v / max(leaf, 1e-9)) for k, v in tot_by_group.most_common()))
        # counters per body
        L.append(f'\n### {point}: counters by body (followers 1+2, iteration {it})\n')
        cnt = collections.defaultdict(lambda: collections.Counter())
        for r in sorted(cen):
            for c in cen[r]['count']:
                if c['it'] in (it, 0) or c['name'] in ('h11_recv', 'h11_sleeps'):
                    key = c['name'] + (' (init)' if c['it'] == 0 and c['it'] != it else '')
                    cnt[key][(r, c['body'])] += c['v']
        L.append('| counter | ' + ' | '.join(['b0', 'b1', 'b2', 'b3+ / none']) + ' | ranks |')
        L.append('|---|---:|---:|---:|---:|---|')
        for name in sorted(cnt):
            byb = collections.Counter()
            rk = set()
            for (r, b), v in cnt[name].items():
                byb[b if 0 <= b < 3 else 'x'] += v; rk.add(r)
            L.append(f'| {name} | ' + ' | '.join(str(byb.get(b, '')) for b in (0, 1, 2, 'x')) + ' | ' + ','.join(map(str, sorted(rk))) + ' |')
        L.append(f'\n### {point}: notes\n')
        seen = set()
        for r in sorted(cen):
            for n in cen[r]['note']:
                key = (r, n['text'])
                if key in seen:
                    continue
                seen.add(key)
                L.append(f'- r{r} it{n["it"]} t={n["t"]:.1f}s: `{n["text"]}`')
        L.append(f'\nHeader: ' + '; '.join(f'r{r} ' + ' '.join(f'{k}={v}' for k, v in cen[r]['head'].items() if k != 'pid') for r in sorted(cen)))
    L.append('\n## Memory peaks (memmon, MiB)\n')
    L.append('| point-arm | rank: host peak RSS / GPU process peak | device used peak | cgroup peak |')
    L.append('|---|---|---:|---:|')
    for point, P in R['points'].items():
        for arm, A in P.items():
            m = A.get('mem') or {}
            if not m:
                continue
            L.append(f'| {point}-{arm} | ' + '; '.join(f'r{r}: {v["hwm"]:.0f} / {v["gpu"]:.0f} ({",".join(v["how"])})' for r, v in sorted(m['ranks'].items())) +
                     f' | {m["dev_used_peak"]:.0f} | {m["cgroup_peak"]:.0f} |')
    if do_trace:
        for point, P in R['points'].items():
            tr = P.get('T', {}).get('trace')
            if not tr:
                continue
            L.append(f'\n## {point} (T arm): GPU-busy union inside each follower\'s particle loop\n')
            for r, x in sorted(tr.items()):
                for itx in x['iterations']:
                    if 'loop_s' not in itx:
                        continue
                    L.append(f'\n**follower {r}, iteration {itx["iter"]}**: loop {itx["loop_s"]:.1f} s, busy union {itx["busy_union_s"]:.1f} s '
                             f'({100 * itx["busy_frac"]:.0f}%), {itx["particles"]} particle ranges.\n')
                    agg = collections.Counter()
                    for g in itx['gpu_share']:
                        agg[(g['body'], g['stage'])] += g['s']
                    L.append('| body | stage at launch | GPU share s |')
                    L.append('|---|---|---:|')
                    for (b, s), v in agg.most_common(14):
                        L.append(f'| {b} | {s} | {v:.2f} |')
                    L.append('\n| kernel / copy | share s | sum s | n |')
                    L.append('|---|---:|---:|---:|')
                    for k in itx['kernels'][:12]:
                        L.append(f'| {k["name"][:60]} | {k["share_s"]:.2f} | {k["sum_s"]:.2f} | {k["n"]} |')
                    cb = collections.Counter()
                    for cpy in itx['copies']:
                        cb[(cpy['body'], cpy['kind'])] += cpy['bytes']
                    L.append('\nCopies (MiB): ' + ', '.join(f'body {b} {k} {v / 1048576:.0f}' for (b, k), v in sorted(cb.items())))
    md = '\n'.join(L) + '\n'
    if md_out:
        Path(md_out).write_text(md)
    else:
        print(md)
    if js_out:
        Path(js_out).write_text(json.dumps(R, indent=1, default=str))


if __name__ == '__main__':
    main()
