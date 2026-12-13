#!/usr/bin/env python3
"""Summarise an ncu --set full details CSV (ncu -i rep --page details --csv) per kernel launch.

usage: ncu_summary.py DETAILS_CSV [--md OUT]
Prints one row per profiled launch: kernel, grid, block, duration, SM and memory throughput, achieved occupancy,
registers, L1/L2 hit rates, and the warp-state section's top stall reasons when present; then per-kernel medians.
"""
import csv, re, statistics, sys
from collections import defaultdict

WANT = {
    'Duration': 'dur', 'Compute (SM) Throughput': 'sm%', 'Memory Throughput': 'mem%', 'DRAM Throughput': 'dram%',
    'Achieved Occupancy': 'occ%', 'Registers Per Thread': 'regs', 'L1/TEX Hit Rate': 'l1hit%', 'L2 Hit Rate': 'l2hit%',
    'Theoretical Occupancy': 'theo%', 'Executed Ipc Active': 'ipc', 'Warp Cycles Per Issued Instruction': 'cpi',
}


def short(name):
    m = re.search(r'(cuda_kernel_\w+|\w+kernel\w*)', name)
    return m.group(1) if m else name[:40]


def main():
    path = sys.argv[1]
    rows = list(csv.DictReader(open(path, newline='')))
    by = defaultdict(dict)
    meta = {}
    for r in rows:
        i = r['ID']
        meta[i] = (short(r['Kernel Name']), r.get('Grid Size', ''), r.get('Block Size', ''))
        mn = r['Metric Name']
        if mn in WANT:
            v = r['Metric Value'].replace(',', '')
            unit = r.get('Metric Unit', '')
            try:
                x = float(v)
            except ValueError:
                continue
            if mn == 'Duration':   # normalise to microseconds
                x = x / 1000. if unit in ('nsecond', 'ns') else (x * 1000. if unit in ('msecond', 'ms') else x)
            elif WANT[mn].endswith('%') and unit != '%':
                continue   # e.g. 'Memory Throughput' also appears in Gbyte/second (memory workload section)
            by[i][WANT[mn]] = x
    cols = ['dur', 'sm%', 'mem%', 'dram%', 'occ%', 'theo%', 'regs', 'l1hit%', 'l2hit%', 'ipc', 'cpi']
    print('| id | kernel | grid | block | ' + ' | '.join(c if c != 'dur' else 'dur us' for c in cols) + ' |')
    print('|---|---|---|---|' + '---:|' * len(cols))
    per = defaultdict(lambda: defaultdict(list))
    for i in sorted(by, key=lambda q: int(q)):
        k, g, b = meta[i]
        print(f'| {i} | {k} | {g} | {b} | ' + ' | '.join(f"{by[i].get(c, float('nan')):.1f}" for c in cols) + ' |')
        for c in cols:
            if c in by[i]:
                per[k][c].append(by[i][c])
    print('\nper-kernel medians')
    for k, d in per.items():
        print(f'{k}: n={len(d["dur"])} ' + ' '.join(f'{c}={statistics.median(v):.1f}' for c, v in d.items()))


if __name__ == '__main__':
    main()
