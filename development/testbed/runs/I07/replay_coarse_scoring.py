#!/usr/bin/env python3
"""CPU likelihood replay at the captured 2D-particle / 3D-reference K1 boundary."""
import argparse
import json
from pathlib import Path

import numpy as np

from replay_diff2 import ada_texture
from replay_fine import array, weights, threshold


def fma32(a, b, c):
    return (a.astype(np.float64) * b.astype(np.float64) + c).astype(np.float32)


def coarse_scores(tex, geom, matrices, image, corr, trans, seed):
    nx, ny, radius, radius2, pad, ymin, zmin = geom
    y, x = np.indices((ny, nx), dtype=np.float32).reshape(2, -1)
    y[y > radius] -= ny  # K1 does not remap x in the middle rows as fine does.
    phase = fma32(x[None, :], trans[:, 0:1], y[None, :] * trans[:, 1:2])
    c, s = np.cos(phase), np.sin(phase)
    scale = np.sqrt(corr * np.float32(.5))
    r, j = image.T
    shifted = np.stack([fma32(c, r, -(s*j)), fma32(c, j, s*r)], axis=-1) * scale[None, :, None]
    shifted = shifted.reshape(len(trans), -1).astype(np.float64)
    inorm = np.square(shifted).sum(axis=1)
    results = []
    for m in matrices.reshape(-1, 3, 3):
        p = fma32(m[:, 0], x[:, None], m[:, 1] * y[:, None]) * np.float32(pad)
        px, py, pz = p.T
        r2 = fma32(pz, pz, fma32(px, px, py * py)).astype(np.int32)
        use = r2 <= radius2
        mirror = px < 0
        p[mirror] *= -1
        p[:, 1] -= ymin
        p[:, 2] -= zmin
        pr = np.zeros_like(image)
        pr[use] = ada_texture(tex, p[use])
        pr[mirror, 1] *= -1
        results.append((pr * scale[:, None]).ravel())
    # Evaluate the distance identity in FP64; this is not the GPU's FP32
    # expanded-form approximation and does not reuse captured GPU scores.
    ref = np.array(results, dtype=np.float64)
    return (seed + np.square(ref).sum(axis=1)[:, None] + inorm - 2*(ref @ shifted.T)).astype(np.float32)


def scatter_scores(scores, orientation_ids, orientation_count):
    if (len(orientation_ids) != len(scores) or np.any(orientation_ids >= orientation_count)
            or np.any(orientation_ids < 0) or np.unique(orientation_ids).size != len(scores)):
        raise ValueError('invalid orientation map')
    full = np.full((orientation_count, scores.shape[1]), -np.inf, dtype=scores.dtype)
    full[orientation_ids] = scores
    return full


def compare(f):
    p = f.with_suffix('')
    info = json.loads(f.read_text())
    nx, ny, r, r2, pad, mx, my, mz, oy, oz, no, nt, seed = p.with_suffix('.geometry').read_text().split()
    nx, ny, r, r2, mx, my, mz, oy, oz, no, nt = map(int, (nx, ny, r, r2, mx, my, mz, oy, oz, no, nt))
    n = info['directions'] * info['psi']
    if nt != info['translations'] or not (0 < no <= n):
        raise ValueError(f'{p}: scorer and reducer inventories disagree')
    image = np.column_stack([array(p, f'image-{v}.f32', '<f4', nx*ny) for v in ('re', 'im')])
    trans = np.column_stack([array(p, f't{v}.f32', '<f4', nt) for v in ('x', 'y')])
    corr = array(p, 'corr.f32', '<f4', nx*ny)
    if np.any(corr < 0):
        raise ValueError(f'{p}: negative correction weights')
    euler = array(p, 'euler.f32', '<f4', 9*no).reshape(no, 3, 3)
    tex = array(p, 'packed.f32', '<f4', mx*my*mz*2).reshape(mz, my, mx, 2)
    orientation = array(p, 'coarse-orient.u64', '<u8', no)
    actual = array(p, 'score.f32', '<f4', n*nt).reshape(n, nt)
    raw = array(p, 'coarse-kernel.f32', '<f4', no*nt).reshape(no, nt)
    if not np.array_equal(raw, actual[orientation]) or np.count_nonzero(actual != np.finfo(np.float32).min) != raw.size:
        raise ValueError(f'{p}: scoring and reducer arrays are not the same call')
    estimate = coarse_scores(tex, (nx, ny, r, r2, float(pad), oy, oz), euler, image, corr, trans, float(seed))
    full = scatter_scores(estimate, orientation, n).ravel()
    op, tp = np.divmod(np.arange(n*nt), nt)
    orient = array(p, 'orient.f32', '<f4', n)
    offset = array(p, 'offset.f32', '<f4', nt)
    bo = array(p, 'orientzero.u8', 'u1', n).astype(bool)
    bt = array(p, 'offsetzero.u8', 'u1', nt).astype(bool)
    w = weights(full, op, tp, orient, offset, bo, bt, estimate.min())
    total = w.sum(dtype=np.float64)
    keep_cut = threshold(w[w > 0], info['fraction'], total)
    cap = info['cap']
    if 0 < cap < (w > 0).sum():
        keep_cut = max(keep_cut, np.partition(w, w.size-cap)[w.size-cap])
    keep = w >= keep_cut
    keep0 = array(p, 'significant.u8', 'u1', n*nt).astype(bool)
    prod = array(p, 'weight.f32', '<f4', n*nt).astype(np.float64)
    prob0 = prod/prod.sum()
    error = np.abs(raw.astype(np.float64) - estimate)
    jaccard = float(np.count_nonzero(keep & keep0) / np.count_nonzero(keep | keep0))
    return dict(call=f.stem, n=int(raw.size), raw_error=float(error.max()),
                relative_min_error=float(np.max(np.abs((raw.astype(np.float64)-raw.min()) - (estimate.astype(np.float64)-estimate.min())))),
                pmax_error=float(abs(info['max']/info['sum']-w.max()/total)),
                posterior_l1=float(np.abs(prob0-w.astype(np.float64)/total).sum()),
                argmax=int(w.argmax()) == info['argmax'], jaccard=jaccard,
                dropped_mass=float(prob0[keep0 & ~keep].sum()))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('capture', type=Path)
    parser.add_argument('first', type=int)
    args = parser.parse_args()
    paths = sorted(args.capture.glob('r*_it*_h*_p*.json'))
    if sorted(int(p.stem.rsplit('_p', 1)[1]) for p in paths) != list(range(args.first, args.first+8)):
        raise SystemExit('incomplete or duplicate particle inventory')
    rows = [compare(path) for path in paths]
    print(json.dumps(rows, indent=2), flush=True)
    if not all(r['raw_error'] <= .01 and r['pmax_error'] <= .005 and r['posterior_l1'] <= .01
               and r['argmax'] and r['jaccard'] >= .999 for r in rows):
        raise SystemExit('I07 coarse scoring pilot gates failed')
    print('I07_K1_COARSE_SCORING_PASS')


if __name__ == '__main__':
    main()
