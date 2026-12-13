#!/usr/bin/env python3
"""Per-follower stage table from RELION_STAGE_TIMERS (+ RELION_MSTEP_TIMERS) blocks in a run.log.

usage: stage_table.py RUN_DIR [RUN_DIR ...]   (each with run.log; MD arms of runs/I63/census.py)
Prints, per run, the followers' blocks (calls > 0) side by side: thread-summed (nested worker) seconds per stage in
registry order. Indented names are sub-stages of the stage above them (ft: of getFourierTransformsAndCtfs, sws: of
storeWeightedSums); the share column is relative to accDoExpectationOneParticle(total), which contains the others.
These are worker totals, not wall. Also prints the largest MSTEP serial phases of ranks 0 and 1 (wall).
"""
import re, sys
from pathlib import Path


def blocks(log):
    out, cur = [], None
    for line in log.splitlines():
        if line.startswith('STAGE_TIMERS'):
            cur = {}
            out.append(cur)
            continue
        m = re.match(r'STAGE (.+?)\s+wall_s\s+([\d.]+)\s+cpu_s\s+([\d.]+)\s+calls\s+(\d+)', line)
        if m and cur is not None:
            cur[m.group(1).rstrip()] = (float(m.group(2)), float(m.group(3)), int(m.group(4)))
    return [b for b in out if any(v[2] > 0 for v in b.values())]


def mstep(log):
    ph = {}
    for line in log.splitlines():
        m = re.match(r'MSTEP rank=(\d+)\s+(.+?)\s+wall_s\s+([\d.]+)', line)
        if m:
            ph.setdefault(int(m.group(1)), []).append((m.group(2).strip(), float(m.group(3))))
    return ph


for d in map(Path, sys.argv[1:]):
    log = (d / 'run.log').read_text(errors='replace')
    bl = blocks(log)
    print(f'## {d.name}: {len(bl)} follower blocks')
    if not bl:
        continue
    names = list(bl[0])   # registry order (sub-stages follow their parent)
    TOT = 'accDoExpectationOneParticle(total)'
    tot = [b[TOT][0] for b in bl]
    print('| stage | ' + ' | '.join(f'f{i+1} worker s' for i in range(len(bl))) + ' | share of total |')
    print('|---|' + '---:|' * len(bl) + '---:|')
    for k in names:
        w = [b.get(k, (0, 0, 0))[0] for b in bl]
        if max(w) < 0.05:
            continue
        label = ('&nbsp;&nbsp;' + k.strip()) if k.startswith('  ') else k
        print(f'| {label} | ' + ' | '.join(f'{x:.2f}' for x in w) + f' | {100 * sum(w) / sum(tot):.1f}% |')
    ph = mstep(log)
    for r in sorted(ph):
        if r in (0, 1):
            top = sorted(ph[r], key=lambda x: -x[1])[:12]
            print(f'MSTEP rank {r}: ' + '; '.join(f'{n} {w:.2f}' for n, w in top))
