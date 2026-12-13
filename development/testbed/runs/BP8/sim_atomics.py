#!/usr/bin/env python3
"""Offline atomic-count model for BP8 on a captured call (RELION_BP8_DUMP file).
Counts per-thread float atomics under several register/shared accumulation policies, plus lower bounds:
  per-pixel distinct voxels (infinite per-thread cache) and block-level distinct voxels (shared-memory merge across
  the pixels of a block, per orientation range)."""
import sys, numpy as np
f = open(sys.argv[1], 'rb')
hd = np.frombuffer(f.read(8 * 12), np.int64); sc = np.frombuffer(f.read(12), np.float32)
img_x, img_y, T, O, max_r2, mx, my, mz, iy, iz, prem = [int(v) for v in hd[:11]]
sigw, norm, pad = [float(v) for v in sc]
np_ = img_x * img_y
h = np.frombuffer(f.read(), np.float32)
re, im, mis, ctf = (h[k * np_:(k + 1) * np_] for k in range(4))
o = 4 * np_; tx = h[o:o + T]; ty = h[o + T:o + 2 * T]; o += 2 * T
w = h[o:o + O * T].reshape(O, T); o += O * T
eu = h[o:o + 9 * O].reshape(O, 9)
sig = w >= sigw
ori = np.nonzero(sig.any(1))[0]
print(f'img {img_x}x{img_y} T {T} O {O} sig_ori {len(ori)} sig_pairs {sig.sum()} pad {pad} mdl {mx}x{my}x{mz}')
pix = np.arange(np_); x = pix % img_x; y = pix // img_x; y = np.where(y > img_y // 2, y - img_y, y)
mr2 = max_r2 * pad * pad
fw_ok = (mis > 0) & (ctf != 0)   # Fweight > 0 (positive weights)
# per orientation: cell id per pixel (or -1)
cells = np.full((len(ori), np_), -1, np.int64)
fr = np.zeros((len(ori), np_, 3), np.float32)
for k, oi in enumerate(ori):
    e = eu[oi]
    xp = (e[0] * x + e[1] * y) * pad; yp = (e[3] * x + e[4] * y) * pad; zp = (e[6] * x + e[7] * y) * pad
    ok = (xp * xp + yp * yp + zp * zp <= mr2) & fw_ok
    neg = xp < 0; xp = np.where(neg, -xp, xp); yp = np.where(neg, -yp, yp); zp = np.where(neg, -zp, zp)
    x0 = np.floor(xp).astype(np.int64); y0 = np.floor(yp).astype(np.int64) - iy; z0 = np.floor(zp).astype(np.int64) - iz
    cells[k] = np.where(ok, z0 * mx * my + y0 * mx + x0, -1)
contrib = (cells >= 0).sum()
print(f'contributions (ori,pixel) {contrib}  tiled atomics {24 * contrib:,}')

def corners(c):
    return np.stack([c, c + 1, c + mx, c + mx + 1, c + mx * my, c + mx * my + 1, c + mx * my + mx, c + mx * my + mx + 1], -1)

def held(ncell):
    # LRU over ncell held cells per pixel; flush = 24 atomics
    held = np.full((np_, ncell), -1, np.int64); flush = 0
    for k in range(len(ori)):
        c = cells[k]; act = c >= 0
        hit = (held == c[:, None]).any(1) & act
        miss = act & ~hit
        # evict LRU (last column) when full
        flush += int(((held[:, -1] >= 0) & miss).sum())
        # move to front: for hits, reorder; simple approach: rebuild row as [c] + others except c
        newh = held.copy()
        # misses: shift right
        newh[miss, 1:] = held[miss, :-1]; newh[miss, 0] = c[miss]
        # hits: move c to front
        if ncell > 1:
            hi = np.nonzero(hit)[0]
            for col in range(1, ncell):
                m = hi[held[hi, col] == c[hi]]
                if len(m):
                    newh[m, 1:col + 1] = held[m, :col]; newh[m, 0] = c[m]
        held = newh
    flush += int((held >= 0).sum())
    return flush * 24

def voxcache(nslots):
    # per-pixel LRU cache of nslots voxels (shared-memory per thread), flush = 3 atomics per voxel
    from collections import OrderedDict
    tot = 0
    seqs = cells.T
    for p in range(np_):
        s = seqs[p]; s = s[s >= 0]
        if len(s) == 0: continue
        cache = OrderedDict()
        for c in s:
            for v in corners(np.int64(c)).tolist():
                if v in cache: cache.move_to_end(v)
                else:
                    cache[v] = 1
                    if len(cache) > nslots: cache.popitem(last=False); tot += 3
        tot += 3 * len(cache)
    return tot

def distinct_per_pixel():
    tot = 0
    for p in range(np_):
        s = cells[:, p]; s = s[s >= 0]
        if len(s): tot += 3 * len(np.unique(corners(s).ravel()))
    return tot

def distinct_per_block(B=128, tile=None):
    tot = 0
    for b0 in range(0, np_, B):
        s = cells[:, b0:b0 + B].ravel(); s = s[s >= 0]
        if len(s): tot += 3 * len(np.unique(corners(s).ravel()))
    return tot

def distinct_per_tile(tw, th):
    tot = 0
    X = x.reshape(img_y, img_x); C = cells.reshape(len(ori), img_y, img_x)
    for r0 in range(0, img_y, th):
        for c0 in range(0, img_x, tw):
            s = C[:, r0:r0 + th, c0:c0 + tw].ravel(); s = s[s >= 0]
            if len(s): tot += 3 * len(np.unique(corners(s).ravel()))
    return tot

for nc in (1, 2, 3, 4):
    print(f'held {nc} cells: atomics {held(nc):,}')
print(f'per-pixel distinct voxels (lower bound, any per-thread cache): {distinct_per_pixel():,}')
print(f'block of 128 consecutive pixels, distinct voxels: {distinct_per_block(128):,}')
for tw, th in ((16, 8), (8, 8), (32, 4)):
    print(f'2D tile {tw}x{th}, distinct voxels: {distinct_per_tile(tw, th):,}')
if len(sys.argv) > 2:
    for ns in (16, 32):
        print(f'per-pixel voxel LRU {ns}: {voxcache(ns):,}')
