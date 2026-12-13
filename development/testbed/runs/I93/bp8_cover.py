#!/usr/bin/env python3
"""I93 Phase 0 M3 (P2 gate) and I92 design 2 input: translation usage of captured BP8 calls.
usage: bp8_cover.py DUMP [DUMP ...] [--k 40]
Per call (one particle): significant pairs (weight >= significant_weight), distinct translations used, and the share of
significant pairs whose translation is among the call's K most-used translations. Prints per-call quantiles and the
pair-weighted coverage over all calls (the P2 gate: >= 70% at K = 40)."""
import sys, struct
import numpy as np

args = [a for a in sys.argv[1:] if not a.startswith('--')]
K = int(sys.argv[sys.argv.index('--k') + 1]) if '--k' in sys.argv else 40
if '--k' in sys.argv:
    args.remove(str(K))
rows = []
for f in args:
    b = open(f, 'rb').read()
    hdr = struct.unpack('12q', b[:96]); sc = struct.unpack('3f', b[96:108])
    imgX, imgY, T, n_or = hdr[0], hdr[1], hdr[2], hdr[3]
    np_ = imgX * imgY
    h = np.frombuffer(b, dtype=np.float32, offset=108)
    o = 4 * np_ + 2 * T
    w = h[o:o + n_or * T].reshape(n_or, T)
    sig = w >= sc[0]
    per_t = sig.sum(axis=0)
    npairs = int(per_t.sum())
    if npairs == 0:
        continue
    top = np.sort(per_t)[::-1][:K].sum()
    rows.append((T, n_or, npairs, int((per_t > 0).sum()), top / npairs, int(top)))
if not rows:
    sys.exit('no calls')
a = np.array([r[1:] for r in rows], dtype=float)
Ts = sorted(set(r[0] for r in rows))
q = lambda c: ' '.join(f'{x:.3g}' for x in np.percentile(a[:, c], [10, 50, 90]))
print(f'BP8COVER calls {len(rows)} T {Ts} K {K}')
print(f'BP8COVER orientations/call p10/50/90: {q(0)}; significant pairs/call: {q(1)}; distinct translations/call: {q(2)}')
print(f'BP8COVER top-{K} share per call p10/50/90: {q(3)}; pair-weighted top-{K} coverage: {a[:, 4].sum() / a[:, 1].sum():.3f}')
