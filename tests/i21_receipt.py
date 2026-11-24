#!/usr/bin/env python3
"""I21 receipt: hashes of binaries, captures, models and replay receipts; per-regime verdict."""
import hashlib, json, sys
from pathlib import Path

R, sha, B = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])

def h(p):
    d = hashlib.sha256()
    with open(p, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            d.update(chunk)
    return d.hexdigest()

def summary(path):
    return {k: int(v) for k, v in (l.split() for l in path.read_text().splitlines())}

out = {'source_sha': sha, 'binaries': {p.name: h(p) for p in sorted((B / 'bin').glob('*'))
                                       if p.name in ('relion_refine', 'relion_refine_mpi', 'i21_replay')},
       'regimes': {}}
ok = True
for regime in ('G3', 'L5'):
    cap = R / f'{regime}-on' / 'capture'
    receipts = [json.loads(p.read_text()) for p in sorted(cap.glob('*.receipt.json'))]
    sums = {p.name: summary(p) for p in sorted(cap.glob('rank*-summary.txt'))}
    cmp = {name: json.loads((R / f'{regime}-{name}.json').read_text()) for name in ('off2-vs-off', 'on-vs-off')}
    passed = bool(receipts) and all(r['pass'] for r in receipts)
    ok = ok and passed
    out['regimes'][regime] = {
        'captures': len(receipts), 'replay_pass': sum(r['pass'] for r in receipts),
        'geometry_identical': sum(r['geometry_identical'] for r in receipts),
        'bitwise_all_values': sum(r['first_vs_golden']['bitwise_equal'] == r['first_vs_golden']['n'] for r in receipts),
        'max_rel': max((r['worst_vs_golden']['max_rel'] for r in receipts), default=None),
        'worst_error_over_bound': max((r['worst_vs_golden']['worst_error_over_bound'] for r in receipts), default=None),
        'argmin_identical': sum(r['first_vs_golden']['argmin'] == r['first_vs_golden']['argmin_ref'] for r in receipts),
        'cfgs': sorted({r['cfg'] for r in receipts}), 'shapes': sorted({(r['O'], r['T'], r['P']) for r in receipts}),
        'rank_summaries': sums,
        'files': {p.name: h(p) for p in sorted(cap.iterdir()) if p.suffix in ('.bin', '.json')},
        'compare': {k: {kk: v.get(kk) for kk in ('n_matched', 'geodesic', 'shift') if kk in v} or v for k, v in cmp.items()},
        'pass': passed}
out['pass'] = ok
(R / 'receipt.json').write_text(json.dumps(out, indent=1) + '\n')
print(json.dumps({k: (v if k != 'regimes' else {r: {kk: vv for kk, vv in d.items() if kk not in ('files', 'compare')}
                                                    for r, d in v.items()}) for k, v in out.items()}, indent=1))
sys.exit(0 if ok else 1)
