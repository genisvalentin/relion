#!/usr/bin/env python3
"""Fail closed on missing ranks, exclusions, incomplete coverage or a byte mismatch."""
import argparse
import json
from pathlib import Path


EXCLUSIONS = ('no_ctf', 'volume', 'tomo', 'multiple_images', 'padded',
              'premultiplied', 'even_zernike', 'magnification', 'shape')
COVERAGE = ('eligible', 'keys', 'payload_bytes', 'compared', 'other_particle',
            'other_iteration', 'both', 'keys_other_particle', 'keys_other_iteration', 'keys_both')
# Expected pairs derived from the frozen I37 trace on the same fixture/iteration schedule.
EXPECTED = {
    'smoke': [(80, 23, 545376, 57, 57, 0, 0, 22, 0, 0),
              (120, 24, 569088, 96, 96, 0, 0, 24, 0, 0)],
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
    errors = []
    for rank, data in enumerate(reports, 1):
        expected = dict(zip(COVERAGE, EXPECTED[case][rank - 1]))
        expected.update(dict.fromkeys(EXCLUSIONS, 0))
        expected.update(rank=rank, version=1, complete=1, key_cap=1024, byte_cap=64 * 1024 * 1024,
                        key_cap_drops=0, byte_cap_drops=0, allocation_drops=0, mismatches=0)
        if case == 'no_ctf':
            expected['no_ctf'] = (80, 120)[rank - 1]
        errors.extend(f'rank {rank} {k}: expected {v}, got {data.get(k)}'
                      for k, v in expected.items() if data.get(k) != v)
    return {'case': case, 'ranks': reports, 'errors': errors}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('case', choices=(*EXPECTED, 'off'))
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
