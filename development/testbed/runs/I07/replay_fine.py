#!/usr/bin/env python3
"""Same-call fine reducer replay, validating candidate IDs against the coarse mask."""
import argparse
import json
from pathlib import Path
import numpy as np


def decode(ids, rot, trans, starts, lengths, info):
    nr_orients = info['directions'] * info['psi']
    nr_trans = info['translations']
    oc, tc = info['rot_children'], info['trans_children']
    if min(nr_orients, nr_trans, oc, tc) <= 0 or not ids.size:
        raise ValueError('empty or invalid fine grid')
    if not (starts.size and lengths.size == starts.size and np.all(lengths > 0)
            and np.array_equal(starts, np.r_[np.uint64(0), lengths.cumsum()[:-1]])
            and lengths.sum() == ids.size):
        raise ValueError('fine jobs do not partition all candidates')
    if np.unique(ids).size != ids.size:
        raise ValueError('duplicate fine candidate IDs')
    # makeJobsForDiff2Fine: ((coarse_id * oc) + rotation_child) * tc + translation_child.
    parent = ids // (oc * tc)
    op, tp = parent // nr_trans, parent % nr_trans
    if (np.any(op >= nr_orients) or np.any(trans >= nr_trans * tc)
            or not np.array_equal(rot, op) or not np.array_equal(trans // tc, tp)
            or not np.array_equal(trans % tc, ids % tc)
            or not np.array_equal(np.repeat(rot[starts], lengths.astype(np.intp)), rot)):
        raise ValueError('fine candidate IDs, job origins and production prior indices disagree')
    return op, tp, parent


def weights(scores, op, tp, orient, offset, bad_orient, bad_offset, minimum):
    m = np.float32(minimum)
    legal = (scores >= m) & ~bad_orient[op] & ~bad_offset[tp]
    logw = ((orient[op] + offset[tp]) + m) - scores
    logw[~legal] = -np.inf
    if not np.isfinite(logw).any():
        raise ValueError('no finite fine log weights')
    shifted = logw + (np.float32(50) - logw.max())
    return np.exp(np.where(shifted < np.float32(-88), -np.inf, shifted))


def threshold(w, fraction, total):
    # Unlike coarse, fine sorts ALL weights, including zeros. The kernel
    # selects the first prefix strictly greater than the discarded mass.
    ordered = np.sort(w)
    prefix = ordered.cumsum(dtype=np.float64)
    i = int(np.searchsorted(prefix, np.float32((1 - fraction) * total), side='right'))
    if i >= ordered.size:
        raise ValueError('no prefix crosses fine threshold')
    return ordered[i]


def array(prefix, suffix, dtype, count):
    file = prefix.with_suffix('.' + suffix)
    dt = np.dtype(dtype)
    if file.stat().st_size != count * dt.itemsize:
        raise ValueError(f'{file}: unexpected record length')
    values = np.fromfile(file, dtype=dt)
    if suffix.endswith('.u8') and np.any(values > 1):
        raise ValueError(f'{file}: invalid Boolean array')
    return values


def compare(fine, coarse_dir, want_local):
    info = json.loads(fine.read_text())
    peer = coarse_dir / fine.name
    coarse = json.loads(peer.read_text())
    for k in ('directions', 'psi', 'translations'):
        if coarse[k] != info[k]:
            raise ValueError(f'{fine}: coarse/fine parent shape differs in {k}')
    if info['local_prior'] != want_local:
        raise ValueError(f'{fine}: incorrect local-prior dispatch')
    prefix, nc, nj = fine.with_suffix(''), info['count'], info['jobs']
    no, nt = info['directions'] * info['psi'], info['translations']
    ids, rot, trans = (array(prefix, n + '.u64', '<u8', nc) for n in ('hidden', 'rot', 'trans'))
    starts, lengths = (array(prefix, n + '.u64', '<u8', nj) for n in ('origin', 'extent'))
    op, tp, parent = decode(ids, rot, trans, starts, lengths, info)
    mask = array(peer, 'significant.u8', 'u1', no * nt).astype(bool)
    if not mask[parent].all():
        raise ValueError(f'{fine}: fine candidate descended from an unselected coarse parent')
    scores = array(prefix, 'score.f32', '<f4', nc)
    actual = array(prefix, 'weight.f32', '<f4', nc)
    minimum, = array(prefix, 'minimum.f64', '<f8', 1)
    orient, offset = (array(prefix, n + '.f32', '<f4', length) for n, length in (('orient', no), ('offset', nt)))
    bo, bt = (array(prefix, n + '.u8', 'u1', length).astype(bool) for n, length in (('orientzero', no), ('offsetzero', nt)))
    expected = weights(scores, op, tp, orient, offset, bo, bt, minimum)
    if (not np.isfinite(actual).all() or np.any(actual < 0) or not np.isfinite(minimum)
            or not np.isfinite(info['cutoff']) or not info['sum'] > 0
            or not np.array_equal(actual > 0, expected > 0)):
        raise ValueError(f'{fine}: invalid or mismatched positive weight support')
    wsum = float(actual.sum(dtype=np.float64))
    expected_sum = float(expected.sum(dtype=np.float64))
    a = actual.astype(np.float64) / wsum
    e = expected.astype(np.float64) / expected_sum
    got = actual >= np.float32(info['cutoff'])
    cutoff_actual = threshold(actual, info['fraction'], info['sum'])
    pred = expected >= threshold(expected, info['fraction'], expected_sum)
    uniq, counts = np.unique(parent, return_counts=True)
    return dict(call=fine.stem, jobs=nj, candidates=nc, parents=int(uniq.size),
                coarse_retained=int(mask.sum()), children_min=int(counts.min()), children_max=int(counts.max()),
                retained=int(got.sum()), retained_mass=float(a[got].sum()), local_prior=want_local,
                weight_l1=float(np.abs(a - e).sum()), pmax_error=abs(float(e.max()) - info['max']/info['sum']),
                sum_rel_error=abs(wsum/info['sum'] - 1), argmax_exact=int(ids[np.argmax(expected)]) == info['argmax'],
                observed_cutoff_exact=float(cutoff_actual) == info['cutoff'],
                jaccard=float((got & pred).sum() / (got | pred).sum()))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('fine', type=Path)
    p.add_argument('coarse', type=Path)
    p.add_argument('--mode', choices=('local', 'global'), required=True)
    args = p.parse_args()
    fine = sorted(args.fine.glob('r*_it*_h*_p*.json'))
    if {p.stem for p in fine} != {p.stem for p in args.coarse.glob('r*_it*_h*_p*.json')}:
        raise ValueError('coarse/fine call inventory differs')
    records = [compare(f, args.coarse, args.mode == 'local') for f in fine]
    print(json.dumps(records, indent=2))
    assert len(records) == 8, records
    assert all(r['observed_cutoff_exact'] and r['argmax_exact'] and r['jaccard'] >= .999
               and r['sum_rel_error'] <= 1e-5 and r['weight_l1'] <= 1e-5 and r['pmax_error'] <= 2e-6
               for r in records), records
    print('I07_FINE_REDUCER_PILOT_PASS')


if __name__ == '__main__':
    main()
