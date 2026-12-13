#!/usr/bin/env python3
"""Testbed cleanup 2026-11-24 (user request): run-output maps, retired datasets, deprecated builds.

  cleanup.py plan     write manifest.tsv (what would be removed) and print totals
  cleanup.py apply    remove exactly what manifest.tsv lists (run under the build/bench lock)

Kept: everything in runs/I52 (active campaign); the final maps of pinned baselines
(run_half{1,2}_class001_unfil.mrc, run_class001.mrc, pp/*) used by gate/size checks;
all star/log/json receipts; active datasets EMPIAR-10028 and EMPIAR-10097; builds
I52, INT3, INT2-bench (REL-v1 / opt/int2), I21-capture, baseline-bench, baseline-prof;
relion-fixed and its build tree (postprocess tool used by every gate). Source worktrees
and branches are untouched, so every removed build can be rebuilt from git.
"""
import os, shutil, sys
from pathlib import Path

T = Path('/opt/relion-opt-tools/testbed')
HERE = Path(__file__).resolve().parent
MANIFEST = HERE / 'manifest.tsv'
ACTIVE_RUNS = {T / 'runs/I52'}
PINNED = {T / 'runs/L3/baseline_pad1', T / 'runs/EMPIAR-10028/baseline-30k-r1', T / 'runs/EMPIAR-10097/baseline-50k-r1'}
PINNED_KEEP = {'run_half1_class001_unfil.mrc', 'run_half2_class001_unfil.mrc', 'run_class001.mrc'}
RETIRED_DATASETS = [T / 'datasets/EMPIAR-10256', T / 'datasets/EMPIAR-13510']   # EXP-FIXTURES; I32
RETIRED_RUNS = [T / 'runs/EMPIAR-10256', T / 'runs/EMPIAR-13510']
# Approved by user: superseded parent subsets and download fragments of the active fixtures.
# Fixture stacks (10028/30k/subset.mrcs, 10097/50k/subset.mrcs) are self-contained; small
# provenance files (manifests, star, sha256) stay.
D = T / 'datasets'
SUPERSEDED = [D / 'EMPIAR-10028/subset.mrcs', D / 'EMPIAR-10028/ranges', D / 'EMPIAR-10028/30k/ranges',
              D / 'EMPIAR-10097/subset.mrcs', D / 'EMPIAR-10097/ranges', D / 'EMPIAR-10097/30k', D / 'EMPIAR-10097/50k/ranges']
KEEP_BUILDS = {'I52', 'INT3', 'INT2-bench', 'I21-capture', 'baseline-bench', 'baseline-prof'}


def dir_size(p):
    return sum(f.stat().st_size for f in p.rglob('*') if f.is_file() and not f.is_symlink())


def plan():
    rows = []
    retired = set(RETIRED_RUNS)
    for root, dirs, files in os.walk(T / 'runs'):
        r = Path(root)
        if any(r == a or a in r.parents for a in ACTIVE_RUNS | retired):
            dirs[:] = []; continue
        pinned = next((p for p in PINNED if r == p or p in r.parents), None)
        for f in files:
            p = r / f
            if not (f.endswith('.mrc') or f.endswith('.mrcs')) or p.is_symlink() or not p.is_file():
                continue
            if pinned and (r == pinned and f in PINNED_KEEP or r == pinned / 'pp'):
                continue
            rows.append(('map', p.stat().st_size, p))
    for d in RETIRED_DATASETS + RETIRED_RUNS + SUPERSEDED:
        if d.is_dir(): rows.append(('tree', dir_size(d), d))
        elif d.is_file(): rows.append(('file', d.stat().st_size, d))
    for b in sorted((T / 'builds').iterdir()):
        if b.is_dir() and b.name not in KEEP_BUILDS:
            rows.append(('build', dir_size(b), b))
    with MANIFEST.open('w') as m:
        for kind, size, p in rows: m.write(f'{kind}\t{size}\t{p}\n')
    tot = {}
    for kind, size, _ in rows:
        n, s = tot.get(kind, (0, 0)); tot[kind] = (n + 1, s + size)
    for k, (n, s) in tot.items(): print(f'{k:6s} {n:6d} items {s / 1e9:8.1f} GB')
    print(f'total  {sum(s for _, s in tot.values()) / 1e9:.1f} GB -> {MANIFEST}')


def apply():
    freed = 0
    for line in MANIFEST.read_text().splitlines():
        kind, size, p = line.split('\t'); p = Path(p)
        assert str(p).startswith(str(T) + '/') and not any(p == a or a in p.parents for a in ACTIVE_RUNS), p
        if kind in ('map', 'file'):
            if p.is_file() and not p.is_symlink(): p.unlink(); freed += int(size)
        elif p.is_dir():
            shutil.rmtree(p); freed += int(size)
    print(f'freed {freed / 1e9:.1f} GB')


if __name__ == '__main__':
    {'plan': plan, 'apply': apply}[sys.argv[1]]()
