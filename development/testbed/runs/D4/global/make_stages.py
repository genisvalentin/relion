#!/usr/bin/env python3
"""make_stages.py - per-run D4 global-only ladder stage table.

Reads the per-run JSON from `refine_report.py table --log-kv D4L`
(runs/D4/reports/<sp>/tables/<flat>.json) and writes
runs/D4/global/<sp>_<arm>_stages.md:

  iter, stage, v, finest step (deg), event, p3/p4/pdeep leaves, pdeep_ms, wall_s (own updates)

Rows cover the own updates of the run (prefix/checkpoint rows are omitted).
"""
import argparse
import json
import os
import sys

T = '/opt/relion-opt-tools/testbed'
REP = os.path.join(T, 'runs/D4/reports')
OUT = os.path.join(T, 'runs/D4/global')

RUNS = [
    ('bg', 'GO'), ('bg', 'GOF'),
    ('ha', 'GO'), ('ha', 'GOF'),
    ('rib', 'GO'), ('rib', 'GOF'),
]

COLS = ['iter', 'stage', 'D4L.v', 'D4L.finest', 'D4L.event', 'D4L.p3_leaves', 'D4L.p4_leaves',
        'D4L.pdeep_leaves', 'D4L.pdeep_ms', 'wall_s']
HDR = ['iter', 'stage', 'v', 'finest_deg', 'event', 'p3_leaves', 'p4_leaves', 'pdeep_leaves',
       'pdeep_ms', 'wall_own_s']


def fmt(v):
    if v is None or v == '':
        return ''
    if isinstance(v, float):
        return ('%.4f' % v).rstrip('0').rstrip('.')
    return str(v)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--only', nargs='*', help='limit to sp:arm entries')
    a = ap.parse_args()
    want = set(a.only or ['%s:%s' % r for r in RUNS])
    made = []
    for sp, arm in RUNS:
        if '%s:%s' % (sp, arm) not in want:
            continue
        flat = 'global_%s_%s' % (sp, arm)
        fn = os.path.join(REP, sp, 'tables', flat + '.json')
        if not os.path.exists(fn):
            print('MISSING %s' % fn, file=sys.stderr)
            continue
        rows = json.load(open(fn))
        lines = ['# D4 global-only stage table: %s/%s (builds/D4G, RELION_D4_LADDER_GLOBAL=1)' % (sp, arm),
                 '',
                 'run dir: `runs/D4/global/%s/%s`; from `refine_report.py table --log-kv D4L` '
                 '(`runs/D4/reports/%s/tables/%s.json`)' % (sp, arm, sp, flat),
                 'own updates only; `wall_own_s` = optimiser.star mtime minus previous; '
                 '`pdeep_*` = passes >= 5 (aggregated); `event` from the D4L line of that iteration', '',
                 '| ' + ' | '.join(HDR) + ' |', '|' + '---|' * len(HDR)]
        n = 0
        tot = 0.0
        for r in rows:
            if r.get('src') != 'own':
                continue
            d = r.get('D4L.event')
            if not d and r.get('stage') is None:
                continue
            vals = []
            for c in COLS:
                v = r.get(c)
                if c == 'wall_s' and isinstance(v, float):
                    vals.append('%.1f' % v)
                elif c == 'iter' and isinstance(v, int):
                    vals.append('it%03d' % v)
                else:
                    vals.append(fmt(v))
            lines.append('| ' + ' | '.join(vals) + ' |')
            n += 1
            if isinstance(r.get('wall_s'), (int, float)):
                tot += r['wall_s']
        lines += ['', '- own updates listed: %d; wall of own updates: %.1f s' % (n, tot)]
        out = os.path.join(OUT, '%s_%s_stages.md' % (sp, arm))
        open(out, 'w').write('\n'.join(lines) + '\n')
        made.append(out)
        print('wrote %s (%d rows)' % (out, n))
    if not made:
        sys.exit('no stage tables written')


if __name__ == '__main__':
    main()
