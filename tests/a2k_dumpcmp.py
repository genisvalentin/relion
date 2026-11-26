#!/usr/bin/env python3
"""Compare RELION_A2_DUMP_DIR coarse diff2 dumps (it<iter>_p<part>_c<class>.f32, O*T float32) of two arms, over the
(particle, class) files present in both. Optional third dir REF = exact direct-form values (RELION_A2_RESCORE_WINDOW=1e30)
gives each arm's own error against the exact score, i.e. the FP32 summation-noise scale.
Usage: a2k_dumpcmp.py T A B [REF]  (T = translations per orientation, for the argmin (o, t) report)
Prints per-file-aggregate metrics and writes a JSON next to stdout if A2K_JSON is set."""
import sys, os, json, glob
import numpy as np

T = int(sys.argv[1]); A, B = sys.argv[2], sys.argv[3]; REF = sys.argv[4] if len(sys.argv) > 4 else None
fa = {os.path.basename(f) for f in glob.glob(A + '/*.f32')}
fb = {os.path.basename(f) for f in glob.glob(B + '/*.f32')}
common = sorted(fa & fb)
if REF:
    common = [f for f in common if os.path.exists(os.path.join(REF, f))]
res = dict(files=len(common), bitwise_identical_files=0, argmin_same=0, entries=0, entries_bitwise=0,
           max_abs=0.0, max_rel=0.0, max_abs_win=0.0, win_set_same=0, top100_same=0, top1000_same=0,
           max_abs_vs_ref_A=0.0, max_abs_vs_ref_B=0.0, max_abs_win_vs_ref_A=0.0, max_abs_win_vs_ref_B=0.0)
WIN = 30.0   # diff2 window above the minimum (weights exp(-30) ~ 1e-13 relative): the entries that carry weight
for f in common:
    a = np.fromfile(os.path.join(A, f), dtype=np.float32).astype(np.float64)
    b = np.fromfile(os.path.join(B, f), dtype=np.float32).astype(np.float64)
    assert a.size == b.size and a.size % T == 0, f
    d = np.abs(a - b)
    res['entries'] += a.size
    res['entries_bitwise'] += int(np.count_nonzero(a == b))
    res['bitwise_identical_files'] += int(np.array_equal(a, b))
    res['max_abs'] = max(res['max_abs'], float(d.max()))
    res['max_rel'] = max(res['max_rel'], float((d / np.abs(a)).max()))
    ia, ib = int(np.argmin(a)), int(np.argmin(b))
    res['argmin_same'] += int(ia == ib)
    wa = a - a.min() < WIN; wb = b - b.min() < WIN
    res['win_set_same'] += int(np.array_equal(wa, wb))
    res['max_abs_win'] = max(res['max_abs_win'], float(d[wa | wb].max()))
    for k in (100, 1000):
        sa = set(np.argpartition(a, k)[:k].tolist()); sb = set(np.argpartition(b, k)[:k].tolist())
        res[f'top{k}_same'] += int(sa == sb)
    if REF:
        r = np.fromfile(os.path.join(REF, f), dtype=np.float32).astype(np.float64)
        wr = r - r.min() < WIN
        res['max_abs_vs_ref_A'] = max(res['max_abs_vs_ref_A'], float(np.abs(a - r).max()))
        res['max_abs_vs_ref_B'] = max(res['max_abs_vs_ref_B'], float(np.abs(b - r).max()))
        res['max_abs_win_vs_ref_A'] = max(res['max_abs_win_vs_ref_A'], float(np.abs(a - r)[wr].max()))
        res['max_abs_win_vs_ref_B'] = max(res['max_abs_win_vs_ref_B'], float(np.abs(b - r)[wr].max()))
        res.setdefault('argmin_same_as_ref_A', 0); res.setdefault('argmin_same_as_ref_B', 0)
        res['argmin_same_as_ref_A'] += int(ia == int(np.argmin(r)))
        res['argmin_same_as_ref_B'] += int(ib == int(np.argmin(r)))
print(json.dumps(res, indent=1))
if os.environ.get('A2K_JSON'):
    json.dump(res, open(os.environ['A2K_JSON'], 'w'), indent=1)
