"""Comparison statistics used by POL-GATES style reports."""
import statistics


def paired_wall(pairs, control='control', candidate='candidate', key='wall'):
    """pairs: list of {control: {...wall}, candidate: {...wall}, first?: name}.

    Returns per-pair percentage deltas (candidate/control - 1), their median and range,
    and the order balance. Matches the estimator used in EXP-INT3 / EXP-I52."""
    deltas, order = [], []
    for p in pairs:
        c, x = p[control][key], p[candidate][key]
        deltas.append(100.0 * (x / c - 1.0))
        order.append(p.get('first'))
    s = sorted(deltas)
    return {'n': len(deltas), 'delta_pct': deltas, 'median_pct': statistics.median(deltas) if deltas else None,
            'min_pct': s[0] if s else None, 'max_pct': s[-1] if s else None,
            'all_same_sign': bool(deltas) and (all(d < 0 for d in deltas) or all(d > 0 for d in deltas)),
            'order': order, 'order_balanced': order.count(control) - order.count(candidate) in (-1, 0, 1)}


def first_divergence(sig_a, sig_b):
    """Index of the first iteration whose schedule signature differs (None if identical)."""
    for i, (a, b) in enumerate(zip(sig_a, sig_b)):
        if a != b:
            return i
    return None if len(sig_a) == len(sig_b) else min(len(sig_a), len(sig_b))


def iteration_matched(log_a, log_b, stage='expectation'):
    """Compare per-iteration timer ``stage`` of two parsed logs (relopt.logs.parse_refine_log).

    Stop the prefix at different iteration IDs or coarse angular/translation sampling.
    When present in both logs, Fourier windows also have to agree. Missing windows (e.g.
    old binaries) remain unknown; missing stage timers are excluded *as pairs*."""
    ia, ib = log_a['iterations'], log_b['iterations']
    a = [it.get('timers', {}).get(stage) for it in ia]
    b = [it.get('timers', {}).get(stage) for it in ib]
    sa = [(it['iteration'], *x[:2]) for it, x in zip(ia, log_a['schedule'])]
    sb = [(it['iteration'], *x[:2]) for it, x in zip(ib, log_b['schedule'])]
    div = first_divergence(sa, sb)
    split_ids = [sig[div][0] for sig in (sa, sb) if div is not None and div < len(sig)]
    prefix = div if div is not None else min(len(a), len(b))
    compared, mismatch, conflict = 0, None, None
    k = prefix
    for i, (left, right) in enumerate(zip(ia[:prefix], ib[:prefix])):
        if left.get('fourier_windows_conflict') or right.get('fourier_windows_conflict'):
            conflict, k = left['iteration'], i
            break
        aw, bw = left.get('fourier_windows'), right.get('fourier_windows')
        if aw and bw:
            compared += 1
            if aw != bw:
                mismatch, k = left['iteration'], i
                break
    pairs = [(x, y) for x, y in zip(a[:k], b[:k]) if x is not None and y is not None]
    sum_a, sum_b = sum(x for x, _ in pairs), sum(y for _, y in pairs)
    per = [100.0 * (x / y - 1.0) for x, y in pairs if y]
    observed_a = [x for x in a if x is not None]
    observed_b = [x for x in b if x is not None]
    return {'stage': stage, 'n_a': len(a), 'n_b': len(b), 'schedules_identical': div is None,
            'first_divergent_iteration': min(split_ids, default=None), 'matched_iterations': k,
            'fourier_windows_compared': compared, 'first_fourier_mismatch_iteration': mismatch,
            'first_fourier_conflict_iteration': conflict, 'matched_timed_iterations': len(pairs),
            'matched_sum_a': round(sum_a, 3) if pairs else None, 'matched_sum_b': round(sum_b, 3) if pairs else None,
            'matched_delta_pct': round(100.0 * (sum_a / sum_b - 1.0), 3) if sum_b else None,
            'matched_median_per_iteration_pct': round(statistics.median(per), 3) if per else None,
            'total_a': round(sum(observed_a), 3) if observed_a else None,
            'total_b': round(sum(observed_b), 3) if observed_b else None}
