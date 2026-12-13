#!/usr/bin/env python3
"""Require a bitwise old/new phase comparison and exact per-body alloc/upload deltas."""
import argparse
import re
from pathlib import Path

p = argparse.ArgumentParser()
p.add_argument('log', type=Path)
p.add_argument('mode', choices=['off', 'on', 'fallback'])
p.add_argument('particles', type=int)
a = p.parse_args()
pattern = re.compile(r'^Q5_TRANSLATION part=(\d+) body=(\d+) values=(\d+) bits=(same|different) store_device_alloc=(\d+) store_upload=(\d+)$', re.M)
text = a.log.read_text()
rows = pattern.findall(text)
assert len(rows) == text.count('Q5_TRANSLATION part='), 'malformed records'
expected = 0 if a.mode == 'fallback' else a.particles
assert len(rows) == expected, f'expected {expected} live phase comparisons, got {len(rows)}'
assert len({r[:2] for r in rows}) == expected, 'duplicate comparisons within a particle/body'
assert all(int(n) > 0 and int(n) % 3 == 0 and eq == 'same' for _, _, n, eq, _, _ in rows)
per_store = int(a.mode == 'off')
assert all(int(alloc) == int(upload) == per_store for _, _, _, _, alloc, upload in rows), 'incorrect alloc/upload count'
print(f'{a.mode}: {len(rows)} same-input phase comparisons; value counts {sorted({int(r[2]) for r in rows})}; store device allocations={sum(int(r[4]) for r in rows)} uploads={sum(int(r[5]) for r in rows)}')
