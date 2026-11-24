#!/usr/bin/env python3
"""Fail closed on missing ranks, exclusions, incomplete coverage or a byte mismatch."""
import argparse
from collections import Counter
import json
from pathlib import Path

from summarize_live_ctf_trace import read_trace, summarize


EXCLUSIONS = ('no_ctf', 'volume', 'tomo', 'multiple_images', 'padded',
              'premultiplied', 'even_zernike', 'magnification', 'shape')
COVERAGE = ('eligible', 'keys', 'payload_bytes', 'compared', 'other_particle',
            'other_iteration', 'both', 'keys_other_particle', 'keys_other_iteration', 'keys_both')
# Expected pairs derived from the frozen I37 trace on the same fixture/iteration schedule.
EXPECTED = {
    'L3': [(47859, 288, 27254784, 47571, 47355, 20511, 20295, 288, 120, 120),
           (46662, 288, 27254784, 46374, 46158, 19998, 19782, 288, 120, 120)],
    'no_ctf': [(0,) * len(COVERAGE)] * 2,
}


def read_report(path):
    data = {}
    for line in path.read_text().splitlines():
        key, value = line.split()
        if key in data or not value.isascii() or not value.isdecimal():
            raise ValueError(f'{path}: invalid row: {line}')
        data[key] = int(value)
    if not data or next(reversed(data)) != 'complete':
        raise ValueError(f'{path}: incomplete report')
    return data


def check(case, directory):
    files = {file.name: file for file in directory.glob('parity-rank*.txt')}
    expected_names = [] if case == 'off' else [f'parity-rank{rank}.txt' for rank in (1, 2)]
    if set(files) != set(expected_names):
        raise ValueError(f'expected {expected_names}, got {sorted(files)}')
    reports = [read_report(files[name]) for name in expected_names]
    smoke_expected = []
    if case == 'smoke':
        # Non-gold-standard MPI followers claim the next work batch dynamically.
        # Use the same-call feasibility trace to independently verify per-rank
        # key/call counts; the fixed single-optics fixture has 24 global keys.
        particles, global_keys = [], set()
        for rank in (1, 2):
            trace = read_trace(directory.parent / 'trace' / f'ctf-rank{rank}.bin')
            if trace.rank != rank or trace.calls != len(trace.records) or {row[10] for row in trace.records} != {1}:
                raise ValueError(f'invalid smoke feasibility trace on rank {rank}')
            particles.extend(row[0] for row in trace.records)
            counts = Counter(row[3:10] + row[11:] for row in trace.records)
            global_keys.update(counts)
            checked = trace.calls - len(counts)
            if checked <= 0:
                raise ValueError(f'no repeated keys on smoke rank {rank}')
            smoke_expected.append((trace.calls, len(counts), summarize(trace)['retain_all_exact_key_payload_bytes'],
                                   checked, checked, 0, 0, sum(n > 1 for n in counts.values()), 0, 0))
        if len(particles) != 200 or len(set(particles)) != 200 or len(global_keys) != 24:
            raise ValueError('smoke fixture did not cover 200 distinct particles and 24 exact keys globally')
    errors = []
    for rank, data in enumerate(reports, 1):
        coverage = smoke_expected if case == 'smoke' else EXPECTED[case]
        expected = dict(zip(COVERAGE, coverage[rank - 1]))
        expected.update(dict.fromkeys(EXCLUSIONS, 0))
        expected.update(rank=rank, version=1, complete=1, key_cap=1024, byte_cap=64 * 1024 * 1024,
                        key_cap_drops=0, byte_cap_drops=0, allocation_drops=0, mismatches=0)
        if case == 'no_ctf':
            if data.get('no_ctf', 0) <= 0:
                errors.append(f'rank {rank}: no no-CTF work')
            expected.pop('no_ctf')
        errors.extend(f'rank {rank} {k}: expected {v}, got {data.get(k)}'
                      for k, v in expected.items() if data.get(k) != v)
    if case == 'no_ctf' and sum(r.get('no_ctf', 0) for r in reports) != 200:
        errors.append('expected exactly 200 no-CTF calls across both followers')
    return {'case': case, 'ranks': reports, 'errors': errors}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('case', choices=('smoke', *EXPECTED, 'off'))
    parser.add_argument('directory', type=Path)
    args = parser.parse_args()
    try:
        if not args.directory.is_dir():
            raise ValueError(f'missing directory: {args.directory}')
        result = check(args.case, args.directory)
    except (OSError, ValueError) as exc:
        result = {'case': args.case, 'errors': [str(exc)]}
    print(json.dumps(result, indent=2))
    return bool(result['errors'])


if __name__ == '__main__':
    raise SystemExit(main())
