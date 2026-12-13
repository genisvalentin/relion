#!/usr/bin/env python3
"""Group captured back-projection dumps by body (orientation count) and replay them through bp8_dacc.
usage: daccreplay.py DUMP_DIR EXE OUT_DIR [--rank 1]
Writes OUT_DIR/calls.tsv and OUT_DIR/<group>_ny<NY>.txt (accumulated) and OUT_DIR/head_single.txt (first 30 head calls).
"""
import argparse, struct, subprocess
from pathlib import Path

GROUPS = (('head', 200, 10**9), ('ssu', 40, 200), ('lsu', 1, 40))


def header(p):
    with open(p, 'rb') as f:
        h = struct.unpack('<12q', f.read(96))
    return dict(T=h[2], O=h[3], mdl=(h[5], h[6], h[7]), img=(h[0], h[1]))


ap = argparse.ArgumentParser()
ap.add_argument('dumps', type=Path); ap.add_argument('exe'); ap.add_argument('out', type=Path); ap.add_argument('--rank', default='1')
a = ap.parse_args()
a.out.mkdir(parents=True, exist_ok=True)
files = sorted(a.dumps.glob(f'r{a.rank}.dump.*'), key=lambda p: int(p.suffix[1:]))
hs = [(p, header(p)) for p in files]
with open(a.out / 'calls.tsv', 'w') as t:
    t.write('file\tT\tO\timage\tmodel\n')
    for p, h in hs:
        t.write(f"{p.name}\t{h['T']}\t{h['O']}\t{h['img']}\t{h['mdl']}\n")
print(f'{len(hs)} dumps on rank {a.rank}')
for g, lo, hi in GROUPS:
    sel = [(p, h) for p, h in hs if lo <= h['O'] < hi]
    if not sel:
        continue
    mdl = sel[0][1]['mdl']
    sel = [str(p) for p, h in sel if h['mdl'] == mdl]
    for ny in ('1', '7') if g == 'head' else ('1',):
        r = subprocess.run([a.exe, ny] + sel, capture_output=True, text=True)
        (a.out / f'{g}_ny{ny}.txt').write_text(r.stdout + r.stderr)
        print(f'== {g}: {len(sel)} calls accumulated, model {mdl}, NY={ny}\n{r.stdout.strip()}{r.stderr.strip()}')
    if g == 'head':
        with open(a.out / 'head_single.txt', 'w') as t:
            for p in sel[:30]:
                r = subprocess.run([a.exe, '1', p], capture_output=True, text=True)
                t.write(f'## {Path(p).name}\n{r.stdout}{r.stderr}')
        print(f'== head single calls: {a.out}/head_single.txt')
