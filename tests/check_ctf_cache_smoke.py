#!/usr/bin/env python3
"""Verify both follower reports on the frozen Q6 200-particle MPI fixture."""
import json
from pathlib import Path
import sys

from check_ctf_byte_parity import EXCLUSIONS, read_report


def check(mode, root):
    names = {p.name for p in root.glob('*.txt')}
    ranks = (1, 2)
    if mode == 'off':
        if names:
            raise ValueError(f'disabled/undocumented mode emitted {sorted(names)}')
        return []
    prefix = 'parity' if mode == 'audit' else 'cache'
    expected = {f'{prefix}-rank{r}.txt' for r in ranks}
    if names != expected:
        raise ValueError(f'expected {sorted(expected)}, found {sorted(names)}')
    rows = [read_report(root / f'{prefix}-rank{r}.txt') for r in ranks]
    for rank, row in zip(ranks, rows):
        def require(**checks):
            errors = {k: (v, row.get(k)) for k, v in checks.items() if row.get(k) != v}
            if errors:
                raise ValueError(f'rank {rank}: expected/actual: {errors}')

        require(version=1, rank=rank, complete=1, mismatches=0)
        require(**{k: 0 for k in EXCLUSIONS if k != mode})
        if mode == 'audit':
            require(key_cap_drops=0, byte_cap_drops=0, allocation_drops=0,
                    compared=row['eligible'] - row['keys'])
            if not 0 < row['keys'] <= 24 or row['compared'] <= 0:
                raise ValueError(f'rank {rank}: inadequate audit coverage: {row}')
        else:
            require(allocation=0, key_cap=0, byte_cap=0, different_size=0, compared=row['hits'])
            require(eligible=row['hits'] + row['inserted'] + row['raced'])
            if mode == 'cache':
                if not 0 < row['inserted'] <= 24 or row['hits'] <= 0 or not 0 < row['payload_bytes'] <= 64 * 1024**2:
                    raise ValueError(f'rank {rank}: inadequate cache coverage: {row}')
            else:
                require(eligible=0, hits=0, inserted=0, raced=0, payload_bytes=0)
                if row[mode] <= 0:
                    raise ValueError(f'rank {rank}: no {mode} fallback coverage')
    calls = 'eligible' if mode in ('audit', 'cache') else mode
    if sum(row[calls] for row in rows) != 200:
        raise ValueError(f'expected 200 {calls} calls across both ranks; got {rows}')
    return rows


if __name__ == '__main__':
    mode, directory = sys.argv[1:]
    try:
        if mode not in ('off', 'audit', 'cache', 'padded', 'no_ctf') or not Path(directory).is_dir():
            raise ValueError(f'invalid mode or directory: {mode}, {directory}')
        print(json.dumps({'mode': mode, 'ranks': check(mode, Path(directory))}, indent=2))
    except (ValueError, KeyError, OSError) as error:
        sys.exit(f'Q6 cache smoke: {error}')
