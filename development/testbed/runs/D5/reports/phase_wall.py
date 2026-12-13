#!/usr/bin/env python3
"""D5 per-phase (global vs local) mean own-update wall from refine_report tables.

Usage: phase_wall.py SPEC LABEL=RUNDIR ...   (tables must already exist via analyse.py)
"""
import json, os, sys

T = '/opt/relion-opt-tools/testbed'


def main():
    spec = sys.argv[1]
    tab = os.path.join(T, 'runs', 'D5', 'reports', spec, 'tables')
    print('| run | global n | global s/upd | local n | local s/upd | own n |')
    print('|---|---|---|---|---|---|')
    for arg in sys.argv[2:]:
        lab = arg.split('=')[0]
        d = json.load(open(os.path.join(tab, lab + '.json')))
        own = [r for r in d if r['iter'] != 'final' and r['src'] == 'own']
        g = [r['wall_s'] for r in own if r['local'] == 'no']
        l = [r['wall_s'] for r in own if r['local'] == 'yes']
        print('| %s | %d | %.1f | %d | %.1f | %d |' % (
            lab, len(g), (sum(g) / len(g) if g else float('nan')),
            len(l), (sum(l) / len(l) if l else float('nan')), len(own)))


if __name__ == '__main__':
    main()
