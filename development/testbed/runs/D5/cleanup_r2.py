#!/usr/bin/env python3
"""D5 cleanup r2: delete per-iteration half maps of the new runs (keeps final maps, STARs, pp, logs) and the
regenerated trunk_regen/ha maps; append every deleted path to runs/D5/deleted_files.txt."""
import os

T = '/opt/relion-opt-tools/testbed/runs/D5'
MAN = os.path.join(T, 'deleted_files.txt')
RUNS = ['ha/N-3', 'ha/FM99-3', 'ha/N-4', 'ha/FM99-4', 'bg/FM99-2']
TRUNKS = ['trunk_regen/ha']

hdr = ('# D5 cleanup 2026-11-28 r2 (architect): per-iteration maps of the interleaved HA repeats, bg/FM99-2\n'
       '# and the regenerated trunk_regen/ha it00N maps; final maps, pp/, STARs, logs, runmon.csv kept.\n'
       '# path size_bytes type\n')

paths = []
for r in RUNS + TRUNKS:
    d = os.path.join(T, r, 'run')
    for f in sorted(os.listdir(d)):
        if f.startswith('run_it') and f.endswith('_class001.mrc'):
            paths.append(os.path.join(d, f))

lines = []
total = 0
for p in paths:
    lst = os.lstat(p)
    kind = 'link' if os.path.islink(p) else 'file'
    size = os.stat(p).st_size if kind == 'link' else lst.st_size
    lines.append('%s %d %s' % (os.path.relpath(p, T), size, kind))
    total += lst.st_size
    os.remove(p)

with open(MAN, 'a') as fh:
    fh.write(hdr)
    fh.write('\n'.join(lines) + '\n')

print('deleted %d paths, %.2f GB' % (len(paths), total / 1e9))
for r in RUNS + TRUNKS:
    left = [f for f in sorted(os.listdir(os.path.join(T, r, 'run'))) if f.endswith('.mrc')]
    print('  %-14s %d .mrc left: %s' % (r, len(left), ' '.join(left)))
