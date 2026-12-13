"""Build comparison summaries from run directories and render Markdown report sections."""
import json
import math
import subprocess
from pathlib import Path

from . import artifacts, logs, stats

LOG_NAMES = ('run.log', 'refine.log', 'L3.log')


def find_log(run_dir):
    for n in LOG_NAMES:
        p = Path(run_dir) / n
        if p.exists():
            return p
    raise FileNotFoundError(f'no RELION log in {run_dir} (looked for {LOG_NAMES})')


def summarize_run(run_dir, arm=None):
    """run-summary.schema.json: parsed log + FSC (if postprocessed) + cache reports + identity."""
    d = Path(run_dir)
    out = {'run_dir': str(d), 'arm': arm, 'log': logs.parse_refine_log(find_log(d))}
    pp = d / 'pp' / 'postprocess.star'
    if pp.exists():
        m = artifacts.fsc_metrics(d)
        m.pop('grid')
        out['fsc'] = m
    caches = artifacts.cache_reports(d)
    out['cache'] = caches or None
    for name in ('command.json', 'env.json'):
        if (d / name).exists():
            j = json.loads((d / name).read_text())
            out['env'] = {k: str(v) for k, v in (j.get('env', j) or {}).items() if k.startswith(('RELION', 'CUDA', 'OMP'))}
            out['exe_sha256'] = j.get('exe_sha256')
    return out


def build_comparison(pairs, *, fixture, control, candidate, pinned=None, iteration_matched=True):
    """pairs: list of (control_dir, candidate_dir, first_arm_name). Returns paired-comparison dict."""
    rows, gates = [], []
    for i, (c_dir, x_dir, first) in enumerate(pairs, 1):
        c, x = summarize_run(c_dir, control), summarize_run(x_dir, candidate)

        def arm(s):
            f = s.get('fsc') or {}
            return {'run_dir': s['run_dir'], 'wall': s['log']['wall_seconds'], 'n_expectations': s['log']['n_expectations'],
                    'expectation_seconds_total': s['log']['expectation_seconds_total'],
                    'masked_0143': f.get('masked_0143'), 'masked_05': f.get('masked_05')}
        row = {'index': i, 'first': first, 'control': arm(c), 'candidate': arm(x)}
        if c.get('fsc') and x.get('fsc'):
            row['fsc_vs_control'] = artifacts.fsc_gate(c_dir, x_dir)
            gates.append(row['fsc_vs_control'])
        if pinned and x.get('fsc'):
            row['fsc_vs_pinned'] = {'control': artifacts.fsc_gate(pinned, c_dir), 'candidate': artifacts.fsc_gate(pinned, x_dir)}
        if iteration_matched:
            row['iteration_matched'] = stats.iteration_matched(x['log'], c['log'])
        rows.append(row)
    wall = stats.paired_wall([{'control': r['control'], 'candidate': r['candidate'],
                               'first': r['first']} for r in rows], 'control', 'candidate')
    wall.pop('order', None)
    q = {'all_pass_010': bool(gates) and all(g['pass_010'] for g in gates),
         'all_pass_strict': bool(gates) and all(g['pass_strict'] for g in gates)}
    if gates:
        q['max_abs_delta_0143'] = max(abs(g['delta_0143']) for g in gates)
        q['max_abs_delta_05'] = max(abs(g['delta_05']) for g in gates)
    sched = [r['iteration_matched']['schedules_identical'] for r in rows if r.get('iteration_matched')]
    return {'fixture': fixture, 'control': control, 'candidate': candidate, 'pinned_reference': str(pinned) if pinned else None,
            'pairs': rows, 'wall': wall, 'quality': q, 'schedules_identical': all(sched) if sched else None}


# ---------------------------------------------------------------- Markdown
def _f(x, nd=1, sign=False):
    if x is None or (isinstance(x, float) and math.isnan(x)):
        return '—'
    return f'{x:+.{nd}f}' if sign else f'{x:.{nd}f}'


def md_comparison(c):
    """Markdown table + verdict lines for a paired comparison (idempotent generated block)."""
    L = [f'Fixture `{c["fixture"]}`; control **{c["control"]}**, candidate **{c["candidate"]}**'
         + (f'; pinned reference `{c["pinned_reference"]}`' if c.get('pinned_reference') else '') + '.', '',
         '| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |',
         '|---|---|---|---|---|---|---|---|---|---|']
    for r in c['pairs']:
        g = r.get('fsc_vs_control') or {}
        im = r.get('iteration_matched') or {}
        d = 100 * (r['candidate']['wall'] / r['control']['wall'] - 1)
        mi = '—'
        if im:
            delta = im.get('matched_delta_pct')
            mi = 'no paired timers' if delta is None else f'{_f(delta, 2, True)}%'
            details = [f'{im["matched_timed_iterations"]}/{im["matched_iterations"]} timed',
                       f'{im["fourier_windows_compared"]} window comparisons']
            for key, label in [('first_divergent_iteration', 'sampling split'),
                               ('first_fourier_mismatch_iteration', 'window mismatch'),
                               ('first_fourier_conflict_iteration', 'conflicting windows')]:
                if im.get(key) is not None:
                    details.append(f'{label} at {im[key]}')
            mi += f' ({", ".join(details)})'
        L.append(f'| {r["index"]} | {r["first"] or "—"} | {_f(r["control"]["wall"])} | {_f(r["candidate"]["wall"])} | {_f(d, 2, True)}% '
                 f'| {r["control"]["n_expectations"]}/{r["candidate"]["n_expectations"]} | {mi} '
                 f'| {_f(g.get("delta_0143"), 4, True)} / {_f(g.get("delta_05"), 4, True)} '
                 f'| {"PASS" if g.get("pass_010") else ("FAIL" if g else "—")} | {"PASS" if g.get("pass_strict") else ("FAIL" if g else "—")} |')
    w, q = c['wall'], c['quality']
    L += ['', f'- **Wall:** n = {w["n"]}, median {_f(w["median_pct"], 2, True)}%, range {_f(w["min_pct"], 2, True)}% to {_f(w["max_pct"], 2, True)}%; '
              f'same sign in all pairs: {"yes" if w["all_same_sign"] else "no"}; order balanced: {"yes" if w["order_balanced"] else "no"}.',
          f'- **Quality:** all pairs pass 0.10 Å: {"yes" if q["all_pass_010"] else "NO"}; strict: {"yes" if q.get("all_pass_strict") else "no"}'
          + (f'; max |Δ0.143| {q["max_abs_delta_0143"]:.4f} Å, max |Δ0.5| {q["max_abs_delta_05"]:.4f} Å.' if 'max_abs_delta_0143' in q else '.')]
    if c.get('schedules_identical') is False:
        L.append('- **Schedule:** at least one pair followed different auto-refine trajectories; its wall delta mixes code and schedule effects (see matched E-step column).')
    pin = [r['fsc_vs_pinned'] for r in c['pairs'] if r.get('fsc_vs_pinned')]
    if pin:
        ok = all(p['control']['pass_010'] and p['candidate']['pass_010'] for p in pin)
        L.append(f'- **Pinned reference:** every arm passes 0.10 Å vs pinned: {"yes" if ok else "NO"}.')
    if w['n'] < 3:
        L.append(f'- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has {w["n"]}.')
    return '\n'.join(L)


def md_nsys(summaries):
    """Markdown for one or more relopt.nsys.summarize() results keyed by rank name."""
    L = []
    for rank, s in summaries.items():
        if not s or not s.get('kernel_launches'):
            L.append(f'- `{rank}`: no kernels (leader or empty)')
            continue
        L += [f'**{rank}** ({s.get("trace") or "trace unknown"}): span {s["span_s"]:.1f} s, {s["kernel_launches"]:,} kernels, kernel sum {s["kernel_sum_s"]:.1f} s, '
              f'GPU busy (kernel union) {s["gpu_busy_kernels_s"]:.1f} s = {100 * s["gpu_busy_kernels_fraction"]:.1f}% of span.', '',
              '| Kernel | s | share | n | avg µs |', '|---|---|---|---|---|']
        L += [f'| `{k["name"][:48]}` | {k["seconds"]:.2f} | {100 * k["share"]:.1f}% | {k["count"]:,} | {k["avg_us"]:.1f} |' for k in s['top_kernels'][:10]]
        if s.get('memcpy'):
            L += ['', '| Copy | host/src → dst | n | GB | GPU s | avg bytes |', '|---|---|---|---|---|---|']
            L += [f'| {m["copy"]} | {m["src"]} → {m["dst"]} | {m["count"]:,} | {m["GB"]:.2f} | {m["gpu_s"]:.2f} | {m["avg_bytes"]:.0f} |' for m in s['memcpy']]
        if s.get('api'):
            L += ['', '| CUDA API | s (summed over threads) | n | avg µs |', '|---|---|---|---|']
            L += [f'| `{a["name"]}` | {a["seconds"]:.2f} | {a["count"]:,} | {a["avg_us"]:.1f} |' for a in s['api'][:10]]
        L.append('')
    return '\n'.join(L).rstrip()


def git_sha(repo, rev='HEAD'):
    return subprocess.run(['git', '-C', str(repo), 'rev-parse', rev], capture_output=True, text=True, check=True).stdout.strip()
