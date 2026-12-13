#!/usr/bin/env python3
"""Replay the posterior reduction of a captured CUDA likelihood coarse call.

This validates scores-to-posterior, not the Fourier image, projection, or grid
reconstruction of the job019 harness. Input arrays are little-endian testbed
files; align by receipt stem (rank, iteration, half, particle), not row order.
"""
import argparse
import json
from pathlib import Path
import re
import numpy as np


def exponent(score, orient, offset, bad_orient, bad_offset, minimum):
    valid = (score >= np.float32(minimum)) & ~bad_orient[:, None] & ~bad_offset[None, :]
    logw = (orient[:, None] + offset[None, :] + np.float32(minimum)) - score
    logw[~valid] = -np.inf
    if not np.isfinite(logw).any():
        raise ValueError('no valid orientations')
    shifted = logw + (np.float32(50) - logw.max())
    return np.where(shifted < np.float32(-88), 0, np.exp(shifted))


def significance(w, fraction, cap, total):
    # CUDA stride scan and NumPy association differ. Use the reported CUDA
    # total for SIGFINAL's threshold, and report any measurable mask mismatch.
    ordered = np.sort(w[w > 0]); prefix = ordered.cumsum(dtype=np.float64)
    threshold = np.float32((1 - fraction) * total)
    i = min(ordered.size - 1, int(np.searchsorted(prefix, threshold, side='right')))
    if cap > 0:
        i = max(i, ordered.size - cap)
    return w >= ordered[i]


def compare(receipt):
    info = json.loads(receipt.read_text())
    prefix = receipt.with_suffix('')
    n, t = info['directions'] * info['psi'], info['translations']

    def load(name, dtype, count):
        path = Path(f'{prefix}.{name}')
        a = np.fromfile(path, dtype=dtype)
        if a.size != count or path.stat().st_size != count * a.dtype.itemsize:
            raise ValueError(f'{path}: unexpected byte/element count')
        return a

    def flag(name, count):
        v = load(name, 'u1', count)
        if np.any(v > 1):
            raise ValueError(f'{prefix}.{name}: invalid boolean')
        return v.astype(bool)

    scores = load('score.f32', '<f4', n*t).reshape(n, t)
    actual = load('weight.f32', '<f4', n*t)
    got = flag('significant.u8', n*t)
    minimum, = load('minimum.f64', '<f8', 1)
    expected = exponent(scores, load('orient.f32', '<f4', n), load('offset.f32', '<f4', t),
                        flag('orientzero.u8', n), flag('offsetzero.u8', t), minimum).ravel()
    assert np.all(np.isfinite(actual)) and np.isfinite(minimum) and np.all(actual >= 0), receipt
    assert np.array_equal(actual > 0, expected > 0), receipt
    exact_mask = significance(actual, info['fraction'], info['cap'], info['sum'])
    pred_mask = significance(expected, info['fraction'], info['cap'], info['sum'])
    actual_p = actual.astype(np.float64) / actual.sum(dtype=np.float64)
    expected_p = expected.astype(np.float64) / expected.sum(dtype=np.float64)
    pmax = info['max']/info['sum']
    jaccard = np.count_nonzero(pred_mask & got) / np.count_nonzero(pred_mask | got)
    return dict(call=prefix.name, size=int(actual.size), positive=int(np.count_nonzero(actual)),
                retained=int(np.count_nonzero(got)), pmax=pmax, pmax_error=abs(pmax-expected_p.max()),
                weight_l1=np.abs(actual_p-expected_p).sum(), jaccard=jaccard,
                weight_mask_exact=bool(np.array_equal(exact_mask, got)),
                argmax_exact=bool(info['argmax'] == np.argmax(expected)),
                sum_relative_error=abs(float(actual.sum(dtype=np.float64))/info['sum']-1))


def selftest():
    ties = np.array([0, 1, 2, 2], dtype=np.float32)
    assert significance(ties, .5, 1, 5).tolist() == [False, False, True, True]
    scores = np.array([[4, 2], [3, 5]], dtype=np.float32)
    z = exponent(scores, np.array([0, 0], np.float32), np.array([0, 0], np.float32),
                 np.array([False, True]), np.array([False, False]), 3.)
    assert z[0, 0] > 0 and np.count_nonzero(z) == 1
    print('I07_REDUCER_SELFTEST_PASS')


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('capture', nargs='?', type=Path)
    cli.add_argument('--min-calls', type=int, default=8)
    cli.add_argument('--both-halves', action='store_true')
    cli.add_argument('--selftest', action='store_true')
    args = cli.parse_args()
    if args.selftest:
        selftest()
    if args.capture is None:
        return
    records = [compare(f) for f in sorted(args.capture.glob('*.json'))]
    assert len(records) >= args.min_calls, records
    if args.both_halves:
        assert {re.search(r'_h(\d+)_', r['call'])[1] for r in records} == {'1', '2'}, records
    print(json.dumps(records, indent=2))
    assert all(r['pmax_error'] <= 2e-6 and r['weight_l1'] <= 1e-5 and r['sum_relative_error'] <= 1e-5
               and r['jaccard'] >= 0.999 and r['weight_mask_exact'] and r['argmax_exact'] for r in records), records
    print('I07_COARSE_REDUCER_PILOT_PASS')


if __name__ == '__main__':
    main()
