#!/usr/bin/env python3
"""Synthetic back-projection calls in the RELION_BP8_DUMP format (bp8_accum/bp8_replay input) to test the BP8 pair
capacity: cuda_kernel_backproject3D_bp8 stages the significant (orientation, translation) pairs of a round in shared
arrays of BP8_CAP_PAIRS = 512 entries; with translation_num > 512 a round holds one orientation, and the host dispatch
admits translation_num up to ACC_TILED_MAX_TRANSLATIONS = 4000.

usage: gen.py OUTDIR    -> OUTDIR/<case>.dump for the cases below (box 64, padding 2, r_max 31, CTF not premultiplied)
"""
import struct, sys
from pathlib import Path
import numpy as np

CASES = {   # name: (translation_num, orientations, significant translations per orientation)
    'A_T400_all': (400, 4, 400),      # within capacity
    'B_T600_500': (600, 4, 500),      # T > 512, but <= 512 significant per orientation
    'C_T600_all': (600, 4, 600),      # 600 significant pairs in one round: 88 beyond capacity
    'D_T1200_all': (1200, 2, 1200),   # 1200 significant pairs in one round
}


def rot(rng):
    q = rng.normal(size=4); q /= np.linalg.norm(q); w, x, y, z = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def main():
    out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
    img_x, img_y, max_r2, pad = 33, 64, 31 * 31, 2.0
    mdl_x, mdl_y, mdl_z, init_y, init_z = 66, 130, 130, -64, -64
    for k, (name, (T, O, nsig)) in enumerate(CASES.items()):
        rng = np.random.default_rng(64000 + k)
        npx = img_x * img_y
        re, im = rng.normal(size=npx), rng.normal(size=npx)
        mis, ctf = rng.uniform(0.5, 1.5, npx), rng.uniform(0.2, 1.0, npx)
        tx, ty = rng.uniform(-0.3, 0.3, T), rng.uniform(-0.3, 0.3, T)
        w = np.zeros((O, T))
        for o in range(O):
            w[o, rng.permutation(T)[:nsig]] = rng.uniform(1.0, 2.0, nsig)   # significant: >= 0.5; others 0
        eul = np.concatenate([rot(rng).ravel() for _ in range(O)])
        hdr = struct.pack('<12q', img_x, img_y, T, O, max_r2, mdl_x, mdl_y, mdl_z, init_y, init_z, 0, 0)
        sc = struct.pack('<3f', 0.5, float(w.sum()), pad)
        data = np.concatenate([re, im, mis, ctf, tx, ty, w.ravel(), eul]).astype('<f4')
        (out / f'{name}.dump').write_bytes(hdr + sc + data.tobytes())
        print(name, 'T', T, 'O', O, 'significant/orientation', nsig)


if __name__ == '__main__':
    main()
