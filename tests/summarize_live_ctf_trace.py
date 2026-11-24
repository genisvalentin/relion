#!/usr/bin/env python3
"""Summarize Q6CTF001 traces without converting key bits to floating point for equality."""
import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass
import json
import math
from pathlib import Path
import struct


@dataclass
class Trace:
    rank: int
    cap: int
    calls: int
    value_bytes: int
    process_iterate_elapsed_ns: int
    process_iterate_cpu_ns: int
    records: list


def read_trace(path):
    with path.open('rb') as f:
        header = f.read(64)
        if len(header) != 64 or header[:8] != b'Q6CTF001':
            raise ValueError(f'{path}: invalid trace header')
        endian = {b'\x04\x03\x02\x01': '<', b'\x01\x02\x03\x04': '>'}.get(header[8:12])
        if not endian:
            raise ValueError(f'{path}: invalid endian marker')
        _, rank, row_bytes, value_bytes, cap, calls, count, elapsed, cpu = struct.unpack_from(
            endian + '4I5Q', header, 8)
        row_format = struct.Struct(endian + '10Q10I')
        if (row_bytes != row_format.size or value_bytes not in (4, 8) or
                not 1 <= cap <= 1048576 or not calls or count != min(calls, cap)):
            raise ValueError(f'{path}: invalid trace counts or layout')
        if path.stat().st_size != len(header) + count * row_bytes:
            raise ValueError(f'{path}: unexpected trace length')
        rows = list(row_format.iter_unpack(f.read(count * row_bytes)))
    float_type = 'f' if value_bytes == 4 else 'd'
    int_type = 'I' if value_bytes == 4 else 'Q'
    for row in rows:
        _, elapsed_ns, cpu_ns, *values = row
        apix_bits, *_, full_x, full_y, x, y, z, n, optics, group, flags = values
        if any(v >= (1 << (8 * value_bytes)) for v in row[3:10]):
            raise ValueError(f'{path}: bad RFLOAT bits')
        apix, = struct.unpack('=' + float_type, struct.pack('=' + int_type, apix_bits))
        if (not math.isfinite(apix) or apix <= 0 or not min(full_x, full_y, x, y) or
                x > full_x // 2 + 1 or y > full_y or (z, n) != (1, 1) or
                not flags & 8 or flags & ~127 or not min(elapsed_ns, cpu_ns)):
            raise ValueError(f'{path}: bad 2D CTF record')
    if not min(elapsed, cpu):
        raise ValueError(f'{path}: missing process iterate times')
    return Trace(rank, cap, calls, value_bytes, elapsed, cpu, rows)


def summarize(trace):
    by_iteration = defaultdict(list)
    for row in trace.records:
        by_iteration[row[10]].append(row)
    prior_particle, prior_pair, prior_key = set(), set(), set()
    largest_particle, key_payload = {}, {}
    grids, per_iteration, reuse = Counter(), [], Counter()
    for iteration, rows in sorted(by_iteration.items()):
        current_particle, current_pair, current_key = {}, set(), {}
        for particle, elapsed, cpu, *rest in rows:
            bits = tuple(rest[:7])
            geometry = tuple(rest[8:14])  # full_x/y and produced x/y/z/n
            optics, group, flags = rest[14:]
            key = (bits, geometry, optics, group, flags)
            pair = (particle, key)
            payload = math.prod(geometry[2:]) * trace.value_bytes
            if particle in prior_particle:
                reuse['prior_iteration_particle_calls'] += 1
            if pair in prior_pair:
                reuse['prior_iteration_particle_exact_calls'] += 1
            if key in prior_key:
                reuse['prior_iteration_exact_key_calls'] += 1
                reuse['prior_iteration_exact_key_thread_cpu_ns'] += cpu
            current_particle[particle] = max(current_particle.get(particle, 0), payload)
            current_pair.add(pair)
            current_key[key] = payload
            grids[(*geometry, bits[0], optics, group, flags)] += 1
        reuse['within_iteration_duplicate_key_calls'] += len(rows) - len(current_key)
        prior_particle.update(current_particle)
        prior_pair.update(current_pair)
        prior_key.update(current_key)
        key_payload.update(current_key)
        for particle, payload in current_particle.items():
            largest_particle[particle] = max(largest_particle.get(particle, 0), payload)
        per_iteration.append(dict(iteration=iteration, calls=len(rows), particles=len(current_particle),
                                  exact_keys=len(current_key), particle_payload_bytes=sum(current_particle.values()),
                                  exact_key_payload_bytes=sum(current_key.values()),
                                  worker_elapsed_sum_ns=sum(r[1] for r in rows),
                                  worker_cpu_sum_ns=sum(r[2] for r in rows)))
    return dict(rank=trace.rank, eligible_calls=trace.calls, retained_records=len(trace.records),
                dropped_records=trace.calls - len(trace.records), record_cap=trace.cap,
                rfloat_bytes=trace.value_bytes, unique_particles=len(prior_particle),
                unique_exact_keys=len(prior_key), unique_particle_key_pairs=len(prior_pair),
                one_max_grid_per_particle_payload_bytes=sum(largest_particle.values()),
                retain_all_exact_key_payload_bytes=sum(key_payload.values()),
                peak_iteration_particle_payload_bytes=max(r['particle_payload_bytes'] for r in per_iteration),
                peak_iteration_exact_key_payload_bytes=max(r['exact_key_payload_bytes'] for r in per_iteration),
                worker_elapsed_sum_ns=sum(r[1] for r in trace.records),
                worker_cpu_sum_ns=sum(r[2] for r in trace.records),
                process_iterate_elapsed_ns=trace.process_iterate_elapsed_ns,
                process_iterate_cpu_ns=trace.process_iterate_cpu_ns,
                **{k: reuse[k] for k in ('prior_iteration_particle_calls', 'prior_iteration_particle_exact_calls',
                                      'prior_iteration_exact_key_calls', 'prior_iteration_exact_key_thread_cpu_ns',
                                      'within_iteration_duplicate_key_calls')},
                grids=[dict(full_xy=key[:2], grid_xyzn=key[2:6],
                            angpix_bits=f'0x{key[6]:0{trace.value_bytes * 2}x}',
                            optics=key[7], group=key[8], flags=key[9], calls=n)
                       for key, n in sorted(grids.items())], iterations=per_iteration)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('path', type=Path, help='trace directory for one refinement (never mix runs)')
    p.add_argument('--ranks', type=int, nargs='+', help='exact set of expected trace ranks')
    p.add_argument('--particles', type=int,
                   help='require each traced iteration to contain particle IDs 0..N-1 exactly once across ranks')
    p.add_argument('--allow-truncated', action='store_true', help='summarize an explicitly partial trace')
    args = p.parse_args()
    try:
        traces = [read_trace(f) for f in args.path.glob('ctf-rank*.bin')]
        ranks = [t.rank for t in traces]
        if not ranks or len(ranks) != len(set(ranks)) or (args.ranks and sorted(ranks) != sorted(args.ranks)):
            raise ValueError(f'unexpected trace ranks {sorted(ranks)}')
        if len({t.value_bytes for t in traces}) != 1:
            raise ValueError('inconsistent RFLOAT widths')
        if not args.allow_truncated and any(t.calls != len(t.records) for t in traces):
            raise ValueError('trace reached record cap; rerun with a larger cap or explicitly allow truncation')
        if args.particles is not None:
            iterations = defaultdict(Counter)
            for trace in traces:
                for row in trace.records:
                    iterations[row[10]][row[0]] += 1
            want = Counter(range(args.particles))
            for iteration, actual in iterations.items():
                if actual != want:
                    raise ValueError(f'iteration {iteration}: particle coverage mismatch; '
                                     f'{len(want - actual)} missing, {sum((actual - want).values())} extra calls')
        per_rank = [summarize(t) for t in sorted(traces, key=lambda t: t.rank)]
        result = dict(assumptions=['Within one run only, optics group identifies immutable optics values '
                                   '(including magnification, symmetric aberrations and CTF constants).',
                                   'Exact hits count only earlier iterations on the same process; no eviction.',
                                   'Payload estimates exclude cache overhead, temporaries, copies and alignment; '
                                   'they are not available memory or a proposed cache size.',
                                   'Worker elapsed/CPU sums are work metrics, not process wall time or speedup.'],
                      worker_totals={k: sum(r[k] for r in per_rank)
                                     for k in ('eligible_calls', 'retained_records', 'dropped_records',
                                               'worker_elapsed_sum_ns', 'worker_cpu_sum_ns')},
                      ranks=per_rank)
    except (OSError, ValueError) as e:
        p.exit(1, f'{e}\n')
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
