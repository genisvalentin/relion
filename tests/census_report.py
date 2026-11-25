#!/usr/bin/env python3
"""Resolve cuda_copy_census output (census-<pid>.tsv + maps-<pid>.txt) to RELION function names.

Usage: census_report.py CENSUS_DIR PASSES_PER_PROCESS_JSON? [--top N]
Groups by (op, small) and by the first frame inside relion_* binaries (skipping libcudart/libc and
inlined AccPtr/CudaShortcuts wrappers), and prints counts per particle-pass if --passes is given.
"""
import argparse, bisect, collections, re, subprocess
from pathlib import Path

OPS = {1: 'H2D', 2: 'D2H', 3: 'D2D', 4: 'copy-other', 10: 'eventRecord'}
WRAPPERS = re.compile(r'AccPtr<|CudaShortcuts::|CudaCustomAllocator|cpyHostToDevice|cpyDeviceToHost|markReadyEvent|getAccValueAt|setAccValueAt|cpToDevice|cpToHost|freeDevice|freeIfSet|~AccPtr|AccPtrBundle|doFreeWhenReady|CudaReadyEventPool')


def load_maps(p):
    mods = []
    for line in Path(p).read_text().splitlines():
        parts = line.split()
        if len(parts) < 6 or not parts[5].startswith('/'):
            continue
        a, b = (int(x, 16) for x in parts[0].split('-'))
        mods.append((a, b, int(parts[2], 16), parts[5]))
    base = {}
    for a, b, off, path in mods:
        if off == 0 and path not in base:
            base[path] = a
    return mods, base


_syms = {}
def symbols(path):
    if path not in _syms:
        out = subprocess.run(['nm', '-C', '--defined-only', path], capture_output=True, text=True).stdout
        rows = []
        for line in out.splitlines():
            m = re.match(r'([0-9a-f]+) [tTwW] (.*)', line)
            if m:
                rows.append((int(m[1], 16), m[2]))
        rows.sort()
        _syms[path] = ([r[0] for r in rows], [r[1] for r in rows])
    return _syms[path]


def resolve(addr, mods, base):
    for a, b, off, path in mods:
        if a <= addr < b:
            if 'relion' not in Path(path).name:
                return Path(path).name, None
            v = addr - base[path]
            keys, names = symbols(path)
            i = bisect.bisect_right(keys, v) - 1
            return Path(path).name, names[i] if i >= 0 else hex(v)
    return '?', None


WRAPPER_FILES = re.compile(r'acc_ptr\.h|shortcuts\.cuh|custom_allocator\.cuh|cuda_utils_cub\.cuh|cuda_mem_utils\.h|acc_utils\.h|stl_|/usr/include|acc_helper_functions\.h|cuda_kernels/helper\.cuh|acc_projectorkernel|cuda_ml_optimiser\.h')
_a2l = {}


def inline_chain(path, vaddrs):
    """addr2line -i for many addresses at once -> {vaddr: [(func, file:line), ...] innermost first}."""
    todo = [v for v in vaddrs if (path, v) not in _a2l]
    if todo:
        out = subprocess.run(['addr2line', '-e', path, '-a', '-i', '-f', '-C'] + [hex(v - 1) for v in todo],
                             capture_output=True, text=True).stdout.splitlines()
        cur, buf = None, []
        for line in out + ['0xEND']:
            if line.startswith('0x'):
                if cur is not None:
                    _a2l[(path, cur + 1)] = [(buf[i], buf[i + 1]) for i in range(0, len(buf) - 1, 2)]
                cur = int(line, 16) if line != '0xEND' else None
                buf = []
            else:
                buf.append(line)
    return {v: _a2l.get((path, v), []) for v in vaddrs}


def source_site(frames, mods, base):
    """First (func, file:line) outside wrapper headers across the inline-expanded stack."""
    flat = []
    for addr in frames:
        for a, b, off, path in mods:
            if a <= addr < b and 'relion' in Path(path).name:
                flat += inline_chain(path, [addr - base[path]])[addr - base[path]]
                break
    for func, loc in flat:
        if '??' not in loc and not WRAPPER_FILES.search(loc):
            return f'{loc.split("/src/")[-1].split(" ")[0]} {func[:60]}', flat
    return None, flat


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('dir'); ap.add_argument('--passes', type=float, default=None, help='particle-passes per process')
    ap.add_argument('--top', type=int, default=25)
    ap.add_argument('--lines', action='store_true', help='key by source file:line via addr2line -i (needs a -g build)')
    a = ap.parse_args()
    by_site = collections.Counter(); totals = collections.Counter(); bytes_ = collections.Counter(); chains = {}
    for tsv in sorted(Path(a.dir).glob('census-*.tsv')):
        pid = tsv.stem.split('-')[1]
        mods, base = load_maps(Path(a.dir) / f'maps-{pid}.txt')
        for line in tsv.read_text().splitlines()[1:]:
            f = line.split('\t')
            op, small, cnt, nb = int(f[0]), int(f[1]), int(f[2]), int(f[3])
            addrs = [int(x, 16) for x in f[4:]]
            names = [resolve(x, mods, base) for x in addrs]
            rel = [n for m, n in names if n]
            site = next((n for n in rel if not WRAPPERS.search(n)), rel[0] if rel else '(no relion frame)')
            if a.lines:
                loc, flat = source_site(addrs, mods, base)
                if loc:
                    site = loc
                    rel = [f'{l.split("/src/")[-1]}' for _, l in flat if '??' not in l]
            key = (OPS.get(op, op), 'small' if small else 'large', site[:110])
            by_site[key] += cnt; bytes_[key] += nb
            chains.setdefault(key, ' <- '.join(n[:60] for n in rel[:4]))
            totals[(OPS.get(op, op), 'small' if small else 'large')] += cnt
    nproc = len(list(Path(a.dir).glob('census-*.tsv')))
    div = (a.passes * nproc) if a.passes else None
    print('## Totals' + (f' (per particle-pass, {nproc} processes x {a.passes:.0f} passes)' if div else ''))
    for k, v in sorted(totals.items()):
        print(f'- {k[0]} {k[1]}: {v:,}' + (f' = {v / div:.2f}/pass' if div else ''))
    print('\n## Top call sites\n\n| op | size | count | per pass | avg bytes | first RELION frame outside wrappers | chain |\n|---|---|---|---|---|---|---|')
    for key, v in by_site.most_common(a.top):
        per = f'{v / div:.2f}' if div else '—'
        print(f'| {key[0]} | {key[1]} | {v:,} | {per} | {bytes_[key] / v:.0f} | `{key[2]}` | {chains[key][:200]} |')


if __name__ == '__main__':
    main()
