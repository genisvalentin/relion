#!/usr/bin/env python3
"""Aggregate i23_edge receipts into the per-case comparison envelope (Markdown).

For every case: number of captures, configs and split-K seen, pass count, and the worst
K1-vs-legacy and K1-vs-K1 relative errors on scores and on score-minus-minimum.
An A3 candidate is held to the K1-vs-legacy column on the same cases.
"""
import glob
import json
import os
import sys

d = sys.argv[1]
rows = {}
order = []
bad = []
for f in sorted(glob.glob(os.path.join(d, '*.json'))):
    try:
        j = json.load(open(f))
    except ValueError as e:  # nan in receipts means non-finite output: treat as failure
        bad.append(f'{os.path.basename(f)}: unreadable receipt ({e})')
        continue
    reg = os.path.basename(f).split('-')[0]
    for c in j['cases']:
        k = c['case']
        if k not in rows:
            rows[k] = dict(n=0, ok=0, regs=set(), cfg=set(), ks=set(), kl=0.0, kls=0.0, kk=0.0, kks=0.0, note=c['note'])
            order.append(k)
        r = rows[k]
        r['n'] += 1
        r['ok'] += bool(c['pass'])
        r['regs'].add(reg)
        r['cfg'].add(c['k1_cfg'])
        r['ks'].add(c['k1_ksplit'])
        r['kl'] = max(r['kl'], c['k1_vs_legacy']['max_rel'])
        r['kls'] = max(r['kls'], c['k1_vs_legacy']['max_rel_score_minus_min'])
        r['kk'] = max(r['kk'], c['k1_vs_k1']['max_rel'])
        r['kks'] = max(r['kks'], c['k1_vs_k1']['max_rel_score_minus_min'])
        if not c['pass']:
            bad.append(f"{os.path.basename(f)}: case {k} failed")

print('| Case | Captures | Regimes | K1 cfg | K1 ksplit | Pass | K1~legacy max rel | K1~legacy score−min | K1~K1 max rel | K1~K1 score−min | Note |')
print('|---|---|---|---|---|---|---|---|---|---|---|')
for k in order:
    r = rows[k]
    ks = sorted(r['ks'])
    ksr = f'{ks[0]}' if len(ks) == 1 else f'{ks[0]}–{ks[-1]}'
    print(f"| {k} | {r['n']} | {' '.join(sorted(r['regs']))} | {'/'.join(map(str, sorted(r['cfg'])))} | {ksr} | "
          f"{r['ok']}/{r['n']} | {r['kl']:.3g} | {r['kls']:.3g} | {r['kk']:.3g} | {r['kks']:.3g} | {r['note']} |")
print()
print('Overall: **PASS**' if not bad else 'Overall: **FAIL**')
for b in bad[:20]:
    print('- ' + b)
sys.exit(0 if not bad else 1)
