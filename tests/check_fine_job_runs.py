#!/usr/bin/env python3
"""Require I82 to compare real fine-job streams against the legacy builder."""
import argparse
import re
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('log', type=Path)
p.add_argument('--min-calls', type=int, default=1)
a = p.parse_args()
s = a.log.read_text(errors='replace')
if re.findall(r'^EXIT_CODE (\d+)$', s, re.M) != ['0']:
    raise SystemExit('expected a successful refinement')
rows = re.findall(r'^I82_FINE_JOBS rank=(\d+) iter=(\d+) checks=(\d+)$', s, re.M)
if not rows:
    raise SystemExit('no live I82 comparisons: missing audited fine-job construction')
checks = sum(int(n) for _, _, n in rows)
if checks < a.min_calls:
    raise SystemExit(f'I82 live audit coverage too low: {checks}')
print(f'I82_LIVE_PARITY_PASS comparisons={checks} rank_iterations={len(rows)}')
