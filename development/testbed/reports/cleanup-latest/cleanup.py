#!/usr/bin/env python3
"""Manifest-first cleanup: preserve binary receipts, final maps and all half-map checkpoints."""
import json
import os
import re
import stat
import subprocess
import sys
from collections import Counter
from pathlib import Path

T = Path('/opt/relion-opt-tools/testbed')
H = Path(__file__).resolve().parent
M = H/'manifest.json'
R = T/'runs'
B = T/'builds'
# Completed comparison families only. Schedule/fork campaigns and raw I07/I50 are excluded.
RUNS = [R/n for n in ('H7', 'H12', 'BP8', 'X10', 'H10', 'I49', 'BacklogReview-20261206', 'Release11/qualification')]
PROTECT = re.compile(r'(baseline|reference|checkpoint|trunk|replay|fork|continu|frozen|(^|[-_])ref($|[-_]))', re.I)
COMBINED = re.compile(r'run(?:_ct[0-9]+)?_it([0-9]+)_class[0-9]+\.mrc$')


def plan():
    rows = {}
    def add(p, reason):
        if p.is_symlink() or p.resolve() != p:
            return
        s = p.stat()
        if stat.S_ISREG(s.st_mode) and s.st_nlink == 1:
            rows[str(p.relative_to(T))] = [reason, s.st_dev, s.st_ino, s.st_size, s.st_mtime_ns, s.st_blocks*512]
    for b in B.iterdir():
        if not b.is_dir() or b.is_symlink() or not (b/'CMakeCache.txt').is_file():
            continue
        for p in b.rglob('*'):
            rel = p.relative_to(b)
            if len(rel.parts) < 2 or rel.parts[0] in {'install', 'bin'} or not p.is_file():
                continue
            if p.suffix in {'.o', '.obj', '.o.d', '.a'} or p.name.endswith('.o.d') or (
                    len(rel.parts) > 2 and rel.parts[0] == 'CMakeFiles' and re.match(r'\d+\.\d+', rel.parts[1]) and p.suffix in {'.bin', '.out'}):
                add(p, 'build objects, archives and compiler probes')
        # cmake --install produced the deployable copy; retain the exact binary
        # entries used by qualification, and any auxiliary executable without a copy.
        if b.name in {'V11-Ada', 'V11-Pascal'}:
            sha = {Path(l.split()[-1]).name for l in (b/'executables.sha256').read_text().splitlines() if l.strip()}
            for p in (b/'bin').iterdir():
                if p.name not in sha and (b/'install/bin'/p.name).is_file() and p.is_file() and not p.is_symlink():
                    add(p, 'build-tree executable already installed')
    for top in RUNS:
        for post in top.rglob('postprocess.star'):
            run = post.parent.parent
            if post.parent.name != 'pp' or any(PROTECT.search(x) for x in run.relative_to(R).parts):
                continue
            final = ('run_class001.mrc', 'run_half1_class001_unfil.mrc', 'run_half2_class001_unfil.mrc')
            if not all((run/n).is_file() for n in final):
                continue
            maps = [(int(m[1]), p) for p in run.iterdir() if p.is_file() and (m := COMBINED.fullmatch(p.name))]
            last = max((i for i, _ in maps), default=0)
            for i, p in maps:
                # Keep the initial and latest map; the half-map pairs and STARs
                # used by --continue aren't in this filename allowlist.
                if 0 < i < last:
                    add(p, 'scored run: older combined map (not checkpoint half-map)')
    # Recovery trials are scratch copies/candidates. Keep log/script provenance,
    # and require the actual benchmark assets to match the canonical receipts.
    scratch = T/'tmp/refrecover'
    dependents = {p.resolve() for p in T.rglob('*') if p.is_symlink()}
    for specimen, subset in (('EMPIAR-10028', '30k'), ('EMPIAR-10097', '50k')):
        fixture = T/'datasets'/specimen/subset
        subprocess.run(['sha256sum', '--quiet', '-c', 'reference.sha256'], cwd=fixture, check=True)
        for p in (scratch/specimen).rglob('*.mrc'):
            if p not in dependents:
                add(p, 'reference recovery scratch map; canonical assets verified')
    return rows


def stats(rows):
    counts = Counter(); sizes = Counter()
    for reason, *_, allocated in rows.values():
        counts[reason] += 1; sizes[reason] += allocated
    return '\n'.join(f'{counts[k]:6d} {sizes[k]/(1024**3):8.3f} GiB  {k}' for k in sorted(counts))


def apply():
    rows = json.loads(M.read_text())
    fresh = plan()
    if not rows or any(fresh.get(k) != v for k, v in rows.items()):
        raise SystemExit('Cleanup plan changed; nothing removed')
    with (H/'removed.jsonl').open('x') as log:
        for k, v in rows.items():
            (T/k).unlink()
            log.write(json.dumps([k, v])+'\n')
        log.flush()
        os.fsync(log.fileno())
    assert all(not (T/k).exists() for k in rows)
    print(stats(rows))


if __name__ == '__main__':
    if sys.argv[1:] == ['plan']:
        rows = plan()
        M.write_text(json.dumps(rows, sort_keys=True, indent=2)+'\n')
        print(stats(rows))
    elif sys.argv[1:] == ['apply']:
        apply()
    else:
        raise SystemExit('usage: cleanup.py plan|apply')
