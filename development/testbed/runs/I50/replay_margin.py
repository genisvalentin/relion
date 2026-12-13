#!/usr/bin/env python3
"""Diagnostic I50 coarse likelihood margin comparison with production priors."""
import argparse
import json
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'I07'))
from replay_coarse_scoring import scatter_scores
from replay_fine import array, weights, threshold

CAP = 16384  # Pinned CUDA scorer default; capture-margin.sh clears RELION_*.
WINDOWS = (0, 4, 8, 16, 30)


def window_selection(raw, bound, upper, seed, window, cap):
    selected = ~(raw >= seed) | (raw - bound <= np.float32(upper + window))
    if selected.sum() > cap:
        return np.ones(raw.shape, dtype=bool)
    return selected


def metrics(ref, kept, candidate):
    j = np.count_nonzero(kept & candidate)/np.count_nonzero(kept | candidate)
    d = float(ref[kept & ~candidate].sum())
    extra = np.count_nonzero(candidate & ~kept)/np.count_nonzero(kept)
    return dict(jaccard=j, dropped_mass=d, extra_parents=extra,
                pass_gate=bool(j >= .999 and d <= 1e-4 and extra <= .20))


def posterior(w, frac, cap, total=None):
    s = float(w.sum(dtype=np.float64))
    cut = threshold(w[w > 0], frac, s if total is None else total)
    if 0 < cap < w.size:
        cut = max(cut, np.partition(w, w.size-cap)[w.size-cap])
    return w.astype(np.float64)/s, w >= cut


def gaps(prob, keep):
    ordered = np.sort(prob[prob > 0])
    reject = prob[(~keep) & (prob > 0)]
    cutoff = float(np.log(prob[keep].min()/reject.max())) if reject.size else None
    top_two = float(np.log(ordered[-1]/ordered[-2])) if ordered.size > 1 else None
    return cutoff, top_two


def compare(path):
    p = path.with_suffix('')
    info = json.loads(path.read_text())
    o, t, pix, batch, b, seed, w0 = p.with_suffix('.i50-geometry').read_text().split()
    o, t, pix, batch, b = map(int, (o, t, pix, batch, b))
    seed, w0 = map(np.float32, (seed, w0))
    nr = info['directions'] * info['psi']
    if t != info['translations'] or not (0 < o <= nr and 0 <= b < batch):
        raise ValueError(f'{p}: incompatible A2 reducer metadata')
    orient_ids = array(p, 'i50-orient.u64', '<u8', o)
    r = array(p, 'i50-r.f32', '<f4', o*batch).reshape(o, batch)[:, b:b+1]
    i = array(p, 'i50-i.f32', '<f4', t)[None]
    k, = array(p, 'i50-upper.u32', '<u4', 1)
    upper = np.uint32(k & 0x7fffffff if k & 0x80000000 else ~k).view(np.float32)
    bound = 2*np.float32(1.01*2**-24)*((4*pix+11)*(r+i)+3*seed) + np.float32(1.01*2**-8)*np.sqrt(r*i)
    raw = array(p, 'i50-tf32.f32', '<f4', o*t).reshape(o, t)
    exact = array(p, 'i50-exact.f32', '<f4', o*t).reshape(o, t)
    prod = array(p, 'score.f32', '<f4', nr*t).reshape(nr, t)
    measured = prod[orient_ids]
    if (not all(np.isfinite(x).all() for x in (raw, exact, measured, r, i)) or
            np.count_nonzero(prod != np.finfo(np.float32).min) != raw.size):
        raise ValueError(f'{p}: full scorer/reducer inventory mismatch')
    op, tp = np.divmod(np.arange(nr*t), t)
    orient, offset = (array(p, f'{v}.f32', '<f4', n) for v, n in (('orient', nr), ('offset', t)))
    bo, bt = (array(p, f'{v}zero.u8', 'u1', n).astype(bool) for v, n in (('orient', nr), ('offset', t)))
    keep0 = array(p, 'significant.u8', 'u1', nr*t).astype(bool)
    def probs(scores, total=None):
        w = weights(scatter_scores(scores, orient_ids, nr).ravel(), op, tp, orient, offset, bo, bt, scores.min())
        return posterior(w, info['fraction'], info['cap'], total)
    minimum, = array(p, 'minimum.f64', '<f8', 1)
    actual, replay_mask = probs(measured, info['sum'])
    prod_weights = array(p, 'weight.f32', '<f4', nr*t).astype(np.float64)
    prod_prob = prod_weights/prod_weights.sum()
    reducer_l1 = float(np.abs(prod_prob-actual).sum())
    if not (minimum == float(measured.min()) and np.array_equal(replay_mask, keep0)
            and actual.argmax() == info['argmax'] and reducer_l1 <= 1e-5):
        raise ValueError(f'{p}: production reducer decision did not replay')
    ref, keep = probs(exact)
    cutoff_gap, top_two_gap = gaps(ref, keep)
    def arm(s, n):
        q, mask = probs(s)
        m = metrics(ref, keep, mask)
        return dict(m, rescored=n, argmax_match=bool(q.argmax() == ref.argmax()))
    modeled = window_selection(raw, bound, upper, seed, w0, CAP)
    if not np.array_equal(np.where(modeled, exact, raw), measured):
        raise ValueError(f'{p}: production rescoring window did not replay')
    arms = dict(raw=arm(raw, 0), production=arm(measured, int(modeled.sum())))
    for w in WINDOWS:
        sel = window_selection(raw, bound, upper, seed, w, CAP)
        scores = np.where(sel, exact, raw)
        arms[f'W{w}'] = arm(scores, int(sel.sum()))
    error = np.abs(raw.astype(np.float64)-exact)
    return dict(call=p.name, n=raw.size, cutoff_gap=cutoff_gap, top_two_gap=top_two_gap,
                max_raw_error=float(error.max()), rms_raw_error=float(np.sqrt(np.square(error).mean())),
                bound_exceeded=int(np.count_nonzero(error > bound)), reducer_l1=reducer_l1, arms=arms)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('capture', type=Path)
    p.add_argument('--holdout', action='store_true')
    q = p.parse_args()
    rows = []
    for regime in ('G3', 'RE2'):
        for first in ((224, 864) if q.holdout else (112, 640)):
            d = q.capture/regime/str(first)/'coarse'
            paths = sorted(d.glob('r*_it*_h*_p*.json'))
            if sorted(int(x.stem.rsplit('_p', 1)[1]) for x in paths) != list(range(first, first+8)):
                raise ValueError(f'{d}: missing or duplicate window particle')
            rows.extend(dict(compare(f), regime=regime, first=first) for f in paths)
    print(json.dumps(rows, indent=2))
    print('I50_SAME_CALL_MARGIN_REPLAY_PASS')


if __name__ == '__main__':
    main()
