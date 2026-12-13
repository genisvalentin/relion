#!/usr/bin/env python3
"""CPU fine diff2 replay of the packed-texture likelihood scoring boundary."""
import argparse
import json
from pathlib import Path
import re
import numpy as np
from replay_fine import array, decode, weights, threshold
from replay_translations import from_sampling_star

_CORNERS = np.array([(i, j, k) for k, j, i in np.ndindex(2, 2, 2)])

def coords(nx, ny, radius):
    y, x = np.indices((ny, nx), dtype=np.float32)
    x[(y > radius) & (y < ny - radius)] = radius
    y[(y > radius) & (y >= ny - radius)] -= ny
    return x.ravel(), y.ravel()


def texture(m, p):
    # Approximate CUDA linear filtering with independently quantized 8-bit
    # fractions. Do not assume separable rounding reproduces hardware tex3D.
    texel = (p.astype(np.float32) + np.float32(.5)).astype(np.float64) - .5
    q = np.rint(texel * 256) / 256
    ijk = np.floor(q).astype(np.intp)
    f = q - ijk
    limits = np.array(m.shape[:3][::-1]) - 1
    lo, hi = np.clip(ijk, 0, limits).T, np.clip(ijk + 1, 0, limits).T
    out = np.zeros((p.shape[0], 2), dtype=np.float64)
    for k in (0, 1):
        for j in (0, 1):
            for i in (0, 1):
                w = np.prod(np.where([i, j, k], f, 1-f), axis=1)
                out += m[(hi if k else lo)[2], (hi if j else lo)[1], (hi if i else lo)[0]] * w[:, None]
    return out


def ada_stencil(points, maxima):
    """Empirical sm_89 float2 TEX coefficients, not a CUDA-wide contract."""
    texel = (points.astype(np.float32) + np.float32(.5)).astype(np.float64) - .5
    texel = np.clip(texel, 0, maxima)
    whole, frac = np.divmod(np.floor(texel*256 + .5).astype(np.int64), 256)
    x, y, z = frac.T[:, :, None]
    cx, cy, cz = _CORNERS.T
    wz = np.where(cz, z, 256-z)
    wxhi = (wz*x + 128)//256
    wzx = np.where(cx, wxhi, wz-wxhi)
    wyhi = (wzx*y + 127 + cx)//256
    return whole[:, None, :] + _CORNERS, np.where(cy, wyhi, wzx-wyhi)


def ada_texture(model, points):
    maxima = np.array(model.shape[:3][::-1])-1
    ijk, q = ada_stencil(points, maxima)
    x, y, z = np.minimum(ijk, maxima).transpose(2, 0, 1)
    return np.sum(model[z, y, x].astype(np.float64) * (q[..., None]/256), axis=1)


def projection(m, geom, x, y, e, sampler=None):
    radius, pad, ymin, zmin = geom
    e = e.reshape(3, 3)
    p = (x[:, None] * e[:, 0] + y[:, None] * e[:, 1]) * np.float32(pad)
    r2 = np.trunc(np.sum(p*p, axis=1)).astype(np.int32)
    mirror = p[:, 0] < 0
    p[mirror] *= -1
    p[:, 1] -= ymin
    p[:, 2] -= zmin
    model = (sampler or texture)(m, p)
    model[mirror, 1] *= -1
    model[r2 > radius] = 0
    return model


def residual(model, particle, corr, x, y, trans, seed):
    phi = x * trans[0] + y * trans[1]
    s, c = np.sin(phi), np.cos(phi)
    a, b = particle.T
    dr = model[:, 0] - (c*a - s*b)
    di = model[:, 1] - (c*b + s*a)
    return seed + .5*np.dot(dr*dr + di*di, corr)


def compare(f, coarse, sampler=None, regenerated_phase=None, regenerated_euler=None):
    p = f.with_suffix('')
    info = json.loads(f.read_text())
    ix, iy, r, r2, pad, mx, my, mz, oy, oz, no, nt, seed = p.with_suffix('.geometry').read_text().split()
    ix, iy, r, r2, mx, my, mz, oy, oz, no, nt = map(int, (ix, iy, r, r2, mx, my, mz, oy, oz, no, nt))
    pad, seed = map(float, (pad, seed))
    n, pix = info['count'], ix*iy
    image = np.column_stack([array(p, f'image-{v}.f32', '<f4', pix) for v in ('re', 'im')])
    captured_phase = np.column_stack([array(p, f't{v}.f32', '<f4', nt) for v in ('x', 'y')])
    trans = captured_phase if regenerated_phase is None else regenerated_phase
    if trans.shape != captured_phase.shape:
        raise ValueError(f'{f}: regenerated phase inventory does not match production')
    phase_error = float(np.max(np.abs(trans - captured_phase)))
    if regenerated_phase is not None and not phase_error <= 1e-6:
        raise ValueError(f'{f}: regenerated phase grid outside tolerance: {phase_error}')
    corr = array(p, 'corr.f32', '<f4', pix)
    rot = array(p, 'scoring-rot.u64', '<u8', n)
    a = array(p, 'trans.u64', '<u8', n)
    gpu_euler = array(p, 'euler.f32', '<f4', no*9).reshape(no, 9)
    eu = gpu_euler if regenerated_euler is None else regenerated_euler
    if eu.shape != gpu_euler.shape:
        raise ValueError(f'{f}: regenerated orientation inventory does not match production')
    euler_error = float(np.max(np.abs(eu - gpu_euler)))
    if regenerated_euler is not None and not euler_error <= 2e-6:
        raise ValueError(f'{f}: regenerated orientation grid outside tolerance: {euler_error}')
    grid = array(p, 'packed.f32', '<f4', mx*my*mz*2).reshape(mz, my, mx, 2)
    ini = array(p, 'initial.f32', '<f4', n)
    raw = array(p, 'score.f32', '<f4', n)
    if np.any(rot >= no) or np.any(a >= nt) or not all(np.isfinite(z).all() for z in (raw, ini, grid, corr, image, eu, trans)):
        raise ValueError(f'{f}: corrupt fine scoring input')
    x, y = coords(ix, iy, r)
    estimate = np.empty_like(raw)
    for i in np.unique(rot):
        m = projection(grid, (r2, pad, oy, oz), x, y, eu[i], sampler)
        for j in np.flatnonzero(i == rot):
            estimate[j] = ini[j] + residual(m, image, corr, x, y, trans[a[j]], seed)
    ids, parent_rot = (array(p, f'{v}.u64', '<u8', n) for v in ('hidden', 'rot'))
    starts, lengths = (array(p, f'{v}.u64', '<u8', info['jobs']) for v in ('origin', 'extent'))
    op, tp, parents = decode(ids, parent_rot, a, starts, lengths, info)
    nc, tc = info['directions']*info['psi'], info['translations']
    if not array(coarse / f.name, 'significant.u8', 'u1', nc*tc)[parents].all():
        raise ValueError(f'{f}: coarse/fine identity mismatch')
    o, t = (array(p, f'{v}.f32', '<f4', d) for v, d in (('orient', nc), ('offset', tc)))
    ozero, tzero = (array(p, f'{v}zero.u8', 'u1', d).astype(bool) for v, d in (('orient', nc), ('offset', tc)))
    # A new scoring array requires its own minimum; do not use the GPU score minimum.
    w = weights(estimate, op, tp, o, t, ozero, tzero, estimate.min())
    prod = array(p, 'weight.f32', '<f4', n)
    s, s0 = w.sum(dtype=np.float64), prod.sum(dtype=np.float64)
    keep, keep0 = w >= threshold(w, info['fraction'], s), prod >= info['cutoff']
    normalized = w.astype(np.float64)/s
    result = dict(call=f.stem, n=n, score_err=float(np.max(np.abs(raw-estimate))),
                argmax=int(ids[w.argmax()]) == info['argmax'], pmax=info['max']/info['sum'],
                pred_pmax=float(normalized.max()), posterior_l1=float(np.abs(normalized-prod.astype(np.float64)/s0).sum()),
                jaccard=float(np.count_nonzero(keep & keep0)/np.count_nonzero(keep | keep0)))
    if regenerated_phase is not None:
        result['phase_error'] = phase_error
    if regenerated_euler is not None:
        result['euler_error'] = euler_error
    return result


def passes(r):
    # Pilot tolerances, not a change to the I50 precision gate.
    return (r['score_err'] <= .01 and abs(r['pmax']-r['pred_pmax']) <= .005
            and r['argmax'] and r['posterior_l1'] <= .01 and r['jaccard'] >= .999)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('fine', type=Path)
    ap.add_argument('coarse', type=Path)
    ap.add_argument('--first', type=int, required=True)
    ap.add_argument('--interpolation', choices=('separable', 'ada'), default='separable')
    ap.add_argument('--sampling-star', type=Path)
    ap.add_argument('--pixel-size', type=float)
    ap.add_argument('--full-box', type=int)
    ap.add_argument('--oversampling', type=int)
    q = ap.parse_args()
    phase_args = (q.sampling_star, q.pixel_size, q.full_box, q.oversampling)
    if any(x is not None for x in phase_args) and any(x is None for x in phase_args):
        ap.error('supply --sampling-star, --pixel-size, --full-box and --oversampling together')
    phase = from_sampling_star(*phase_args) if q.sampling_star else None
    receipts = sorted(q.fine.glob('r*_it*_h*_p*.json'))
    ids = [int(re.search(r'_p(\d+)$', f.stem)[1]) for f in receipts]
    if sorted(ids) != list(range(q.first, q.first+8)):
        raise ValueError(f'wrong sample {ids}')
    sampler = ada_texture if q.interpolation == 'ada' else texture
    rows = [compare(f, q.coarse, sampler, regenerated_phase=phase) for f in receipts]
    print(json.dumps(rows, indent=2), flush=True)
    failed = [r['call'] for r in rows if not passes(r)]
    if failed:
        raise SystemExit(f'Fine scoring pilot gates failed on {len(failed)}/{len(rows)} calls: {", ".join(failed)}')
    print('I07_FINE_DIFF2_REPLAY_PASS')


if __name__ == '__main__':
    main()
