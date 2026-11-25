#!/usr/bin/env python3
"""Summarise A2_STATS lines (one per process; MPI followers + leader) of every regime.log under the given dirs.
Usage: a2b_stats.py DIR... -> one Markdown row per run with the summed counters."""
import re, sys
from pathlib import Path
KEYS = ['particles_total', 'particles_batched', 'particles_v3_in_block', 'particles_full_fallback', 'particles_singleton_v3',
        'blocks', 'subblocks', 'admission_splits', 'groups', 'proj_builds', 'proj_alloc_fail',
        'small_group', 'no_proj', 'workspace', 'cublas', 'ineligible', 'geometry', 'mismatch',
        'gemm', 'v3', 'total', 'multiclass', 'entries_scored_by_gemm', 'rescored', 'overflow_members', 'negative']
print('| run | exit | ' + ' | '.join(KEYS) + ' | errors |')
print('|---' * (len(KEYS) + 3) + '|')
for d in sys.argv[1:]:
    for log in sorted(Path(d).rglob('regime.log')):
        txt = log.read_text(errors='replace')
        tot = {k: 0 for k in KEYS}; n = 0
        for line in txt.splitlines():
            if not line.startswith('A2_STATS') and 'A2_STATS' not in line: continue
            n += 1
            for k in KEYS:
                m = re.search(r'[ {]' + k + r'=([0-9]+)', line)
                if m: tot[k] += int(m.group(1))
        ex = re.findall(r'EXIT_CODE (\d+)', txt)
        errs = len(re.findall(r'ERROR|REPORT_ERROR|out of memory', txt))
        rel = log.parent.relative_to(Path(d).parent)
        print(f'| {rel} | {ex[-1] if ex else "?"} | ' + ' | '.join(str(tot[k]) if n else '-' for k in KEYS) + f' | {errs} |')
