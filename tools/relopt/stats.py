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

    Only the common prefix of identical schedule signatures (coarse sampling, translations,
    resolution) is like-for-like. Reports prefix sums/deltas and where the schedules split,
    so a wall difference caused by a different number of iterations is not attributed to code."""
    a = [it.get('timers', {}).get(stage) for it in log_a['iterations']]
    b = [it.get('timers', {}).get(stage) for it in log_b['iterations']]
    sa = [tuple(x[:2]) for x in log_a['schedule']]   # sampling only; resolution floats can differ in the last digit
    sb = [tuple(x[:2]) for x in log_b['schedule']]
    div = first_divergence(sa, sb)
    k = div if div is not None else min(len(a), len(b))
    pa = [x for x in a[:k] if x is not None]; pb = [x for x in b[:k] if x is not None]
    per = [100.0 * (x / y - 1.0) for x, y in zip(a[:k], b[:k]) if x and y]
    return {'stage': stage, 'n_a': len(a), 'n_b': len(b), 'schedules_identical': div is None,
            'first_divergent_iteration': (div + 1) if div is not None else None, 'matched_iterations': k,
            'matched_sum_a': round(sum(pa), 3), 'matched_sum_b': round(sum(pb), 3),
            'matched_delta_pct': round(100.0 * (sum(pa) / sum(pb) - 1.0), 3) if pb and sum(pb) else None,
            'matched_median_per_iteration_pct': round(statistics.median(per), 3) if per else None,
            'total_a': round(sum(x for x in a if x), 3), 'total_b': round(sum(x for x in b if x), 3)}
