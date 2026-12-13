"""Fine-grained resolution metrics from relion_postprocess output: interpolated 0.143 / 0.5 crossings of the
corrected (masked) and unmasked FSC, plus the mean corrected FSC over shells 60..120 ("FSC area", sensitive to small changes).
Usage: fsc_metrics.py RUN_DIR [RUN_DIR ...]"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from starfile_np import read_star
def cross(res_inv, f, thr):
    for i in range(1, len(f)):
        if f[i] < thr and f[i-1] >= thr:
            x = res_inv[i-1] + (thr - f[i-1]) * (res_inv[i] - res_inv[i-1]) / (f[i] - f[i-1])
            return 1.0 / x
    return float('nan')
def measure(run):
    st = read_star(os.path.join(run, 'pp', 'postprocess.star'))
    loop = st.block('fsc').first_loop
    def col(name):
        return np.asarray(loop[name], dtype=float)
    r = col('rlnResolution')
    corrected = col('rlnFourierShellCorrelationCorrected')
    unmasked = col('rlnFourierShellCorrelationUnmaskedMaps')
    shells = col('rlnSpectralIndex')
    band = corrected[(shells >= 60) & (shells <= 120)]
    mean = band.mean() if band.size == 61 else float('nan')
    valid = np.isfinite(r).all() and np.isfinite(corrected).all() and (np.diff(r) > 0).all()
    return (cross(r, corrected, 0.143) if valid else float('nan'),
            cross(r, corrected, 0.5) if valid else float('nan'),
            cross(r, unmasked, 0.143), mean), r


def main():
    import argparse
    parser = argparse.ArgumentParser(description='Read corrected masked FSC crossings. Gate inputs must use the same postprocess mask and settings.')
    parser.add_argument('--gate', action='store_true', help='Require both crossings within 0.10 Å of the first run; exit 1 on failure.')
    parser.add_argument('runs', nargs='+')
    args = parser.parse_args()
    if args.gate and len(args.runs) < 2:
        parser.error('--gate requires a baseline and at least one candidate')
    baseline = None
    passed = True
    for run in args.runs:
        values, grid = measure(run)
        name = os.path.basename(run.rstrip('/'))
        print(('%-28s masked0.143 %.4f  masked0.5 %.4f  unmasked0.143 %.4f  meanFSC[60:120] %.5f') % (name, *values))
        if baseline is None:
            baseline, reference_grid = values, grid
        elif args.gate:
            deltas = np.asarray(values) - baseline
            matched_grid = np.array_equal(grid, reference_grid)
            finite = np.isfinite(deltas[:2]).all()
            relaxed = matched_grid and finite and (deltas[:2] <= 0.10).all()  # one-sided (user rule 2026-11-28): finer crossings always pass
            strict = matched_grid and finite and (abs(deltas[:2]) <= 0.02).all() and abs(deltas[3]) <= 0.005
            print(f'  grid={"match" if matched_grid else "MISMATCH"}  delta A: 0.143={deltas[0]:+.5f} 0.5={deltas[1]:+.5f}; mean FSC delta={deltas[3]:+.5f}; 0.10 A={"PASS" if relaxed else "FAIL"}; strict={"PASS" if strict else "FAIL"}')
            passed &= relaxed
    return 0 if passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
