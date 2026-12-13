#!/usr/bin/env python3
"""Replay captured back-projection calls (RELION_BP8_DUMP files from the census OCAP arm) through bp8_accum:
BB7 tiled twice (atomic-order floor), BP8, and a double-precision host reference.

usage: capreplay.py DUMP_DIR BP8_ACCUM OUT_DIR [--min-o 200] [--max-o 100000] [--rank 1] [--accum 120] [--single 40]
                    [--ny 1,7]
Groups the dumps of one follower rank by orientation count (header field 3): calls with min_o <= O < max_o are
replayed (a) accumulated, up to --accum calls into one volume, for each NY (BP8 orientation ranges), and (b) one call
at a time for the first --single calls (NY = 1). Writes OUT_DIR/accum_ny<NY>.txt, OUT_DIR/single.tsv and
OUT_DIR/calls.tsv (file, T, O, significant pairs, pairs per orientation, image size).
"""
import argparse, re, struct, subprocess, sys
from pathlib import Path
import numpy as np


def header(p):
    with open(p, 'rb') as f:
        h = struct.unpack('<12q', f.read(96)); sc = struct.unpack('<3f', f.read(12))
        img_x, img_y, T, O = h[0], h[1], h[2], h[3]
        np_ = img_x * img_y
        f.seek(108 + 4 * (4 * np_ + 2 * T))
        w = np.frombuffer(f.read(4 * O * T), '<f4')
    nsig = int((w >= sc[0]).sum())
    return dict(T=T, O=O, img_x=img_x, img_y=img_y, mdl=(h[5], h[6], h[7]), sig=nsig, sigw=sc[0])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('dumps', type=Path); ap.add_argument('exe'); ap.add_argument('out', type=Path)
    ap.add_argument('--min-o', type=int, default=200); ap.add_argument('--max-o', type=int, default=100000)
    ap.add_argument('--rank', default='1'); ap.add_argument('--accum', type=int, default=120)
    ap.add_argument('--single', type=int, default=40); ap.add_argument('--ny', default='1,7')
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    files = sorted(a.dumps.glob(f'r{a.rank}.dump.*'), key=lambda p: int(p.suffix[1:]))
    sel = []
    with open(a.out / 'calls.tsv', 'w') as t:
        t.write('file\tT\tO\tsig_pairs\tpairs_per_orientation\timage\tmodel\n')
        for p in files:
            h = header(p)
            t.write(f"{p.name}\t{h['T']}\t{h['O']}\t{h['sig']}\t{h['sig'] / max(h['O'], 1):.1f}\t{h['img_x']}x{h['img_y']}\t{h['mdl']}\n")
            if a.min_o <= h['O'] < a.max_o:
                sel.append((p, h))
    if not sel:
        sys.exit('no calls in the orientation range')
    mdl = sel[0][1]['mdl']
    sel = [(p, h) for p, h in sel if h['mdl'] == mdl]
    print(f'{len(files)} dumps, {len(sel)} with {a.min_o} <= O < {a.max_o} and model {mdl}; '
          f"median O {int(np.median([h['O'] for _, h in sel]))}, median pairs/orientation "
          f"{np.median([h['sig'] / h['O'] for _, h in sel]):.1f}, T {sorted({h['T'] for _, h in sel})}")
    acc = [str(p) for p, _ in sel[:a.accum]]
    for ny in a.ny.split(','):
        r = subprocess.run([a.exe, ny] + acc, capture_output=True, text=True)
        (a.out / f'accum_ny{ny}.txt').write_text(r.stdout + r.stderr)
        print(f'== accumulated {len(acc)} calls, NY={ny}\n' + r.stdout.strip())
    with open(a.out / 'single.tsv', 'w') as t:
        t.write('file\tO\tsig_pairs\tchan\tfloor\tbp8_vs_tiled\ttiled_vs_ref\tbp8_vs_ref\n')
        for p, h in sel[:a.single]:
            r = subprocess.run([a.exe, '1', str(p)], capture_output=True, text=True).stdout
            for m in re.finditer(r'^(\d) sum-volume floor rel_rms (\S+)\s+bp8 rel_rms (\S+).*vs double ref: tiled (\S+)\s+bp8 (\S+)', r, re.M):
                t.write(f"{p.name}\t{h['O']}\t{h['sig']}\t{m[1]}\t{m[2]}\t{m[3]}\t{m[4]}\t{m[5]}\n")
    rows = [l.split('\t') for l in (a.out / 'single.tsv').read_text().splitlines()[1:]]
    for c in '012':
        rr = [r for r in rows if r[3] == c]
        if rr:
            f = lambda i: np.array([float(r[i]) for r in rr])
            print(f'single calls, channel {c}: floor median {np.median(f(4)):.2e}; bp8 vs tiled median {np.median(f(5)):.2e} '
                  f'max {f(5).max():.2e}; vs ref: tiled median {np.median(f(6)):.2e}, bp8 median {np.median(f(7)):.2e} max {f(7).max():.2e}')


if __name__ == '__main__':
    main()
