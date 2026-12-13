#!/usr/bin/env python3
"""Read-only offline screens. Votes are evaluated before the named expectation."""
from collections import Counter
from pathlib import Path
import re

ROOT = Path('/opt/relion-opt-tools/testbed/runs')
VOTE = re.compile(
    r'Auto-refine: Iteration= (\d+)\s*\n\s*Auto-refine: Resolution= ([\d.]+) \(no gain for (\d+) iter\)\s*\n'
    r'\s*Auto-refine: Changes in angles= [^\n]+ \(no gain for (\d+) iter\)')
ORDER = re.compile(r'^\s*_rlnHealpixOrder\s+(\d+)\s*$', re.M)
MODE = re.compile(r'Auto-refine: Angular step= [\d.]+ degrees; local searches= (true|false)')


def load(log, maps):
    text = log.read_text(errors='replace')
    rows = []
    by_iteration = dict()
    for path in maps.glob('run_it*_sampling.star'):
        it = int(path.name.split('_')[1][2:])
        m = ORDER.search(path.read_text())
        if m is not None:
            by_iteration[it] = int(m[1])
    votes = list(VOTE.finditer(text))
    for k, vote in enumerate(votes):
        it, res, r, h = vote.groups()
        it = int(it)
        end = votes[k + 1].start() if k + 1 < len(votes) else len(text)
        mode = MODE.search(text, vote.end(), end)
        if it not in by_iteration:
            continue
        if mode is None and it == 1:
            # The initial CC phase does not always print an angular-mode line.
            assert by_iteration[it] == 2 and 'Expectation iteration 1' in text[vote.end():end]
            local = 'false'
        else:
            assert mode is not None, (log, it)
            local = mode[1]
        rows.append((it, by_iteration[it], local, float(res), int(r), int(h)))
    assert len(rows) >= 8 and [row[0] for row in rows] == list(range(1, len(rows) + 1)), (log, rows)
    return rows


def d6(name, log, maps):
    rows = load(log, maps)
    order2 = [row for row in rows if row[1] == 2 and row[2] == 'false']
    assert order2 and len(rows) > len(order2) and rows[len(order2)][1] == 3
    blockers = Counter()
    print(f'\n{name}: source {log.relative_to(ROOT)} — counters from the previous update')
    print('expectation order resolution_A resol_no_gain hidden_no_gain bind')
    for it, order, _, res, r, h in order2 + [rows[len(order2)]]:
        tag = ('enter' if it == 1 else 'advance' if order != 2 else
               'both' if r == h == 0 else 'resolution' if r == 0 else 'hidden' if h == 0 else 'other')
        if tag not in ('enter', 'advance'):
            blockers[tag] += 1
        print(it, order, res, r, h, tag)
    print(f'order-2 expectations={len(order2)} same-order decisions={sum(blockers.values())} blockers={dict(blockers)}')
    local = [(it, o) for it, o, mode, *_ in rows if mode == 'true']
    print(f'H5: non-final local max coarse order={max(o for _, o in local)}; registered local updates={len(local)}')


for name, path in [('BG historical', 'A2k/qual/l3/kc-r1'), ('RIB historical', 'A2k/qual/rib/kc'),
                   ('BG opt/int11', 'H12/h14ph/ph8')]:
    p = ROOT / path
    d6(name, p / 'run.log', p / 'run')
