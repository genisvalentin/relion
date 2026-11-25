#!/usr/bin/env python3
"""D0 step 1: per-update trajectory inventory of one auto-refine run.

For every iteration k (one align-reconstruct cycle = one map update) it records:
  * schedule: HEALPix order / angular step, local searches, offset range and step, current (active) image size;
  * RELION's gate inputs as logged: working resolution, changes in angles/offsets, the two "no gain" counters,
    estimated angular/offset accuracy;
  * time per update (output-file mtimes);
  * half-map signal under common processing: corrected masked FSC of the iteration's half-maps
    (relion_postprocess, same mask and pixel size as the acceptance postprocessing, ad-hoc B-factor 0 because the
    B-factor fit needs < 10 A; the corrected FSC does not depend on it). Crossings and mean FSC (shells 60-120) use
    relopt.artifacts.fsc_metrics, i.e. the acceptance arithmetic.
Iteration maps are RELION's per-iteration regularised reconstructions (run_itNNN_half?_class001.mrc), not _unfil
maps; the comparison across iterations uses identical processing.

Usage: d0_inventory.py RUN_DIR OUT_DIR --mask MASK --angpix A [--jobs N]
"""
import argparse, concurrent.futures as cf, glob, json, os, re, subprocess, sys
from pathlib import Path

sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.artifacts import fsc_metrics  # noqa: E402

PP = '/opt/relion-opt-tools/relion-fixed/bin/relion_postprocess'


def star_value(path, label):
    m = re.search(r'^_%s\s+(\S+)' % re.escape(label), Path(path).read_text(), re.M)
    return m.group(1) if m else None


def log_blocks(run_log):
    """Per-iteration 'Auto-refine:' lines from the leader's stdout (run.log)."""
    txt = Path(run_log).read_text()
    out = {}
    for blk in re.split(r'Auto-refine: Iteration= ', txt)[1:]:
        # RELION prints these lines at the start of iteration N; they describe the outcome of iteration N-1.
        it = int(blk.split()[0]) - 1
        d = {}
        m = re.search(r'Resolution= ([\d.]+) \(no gain for (\d+) iter\)', blk)
        if m: d['log_resolution_A'], d['no_resol_gain'] = float(m.group(1)), int(m.group(2))
        m = re.search(r'Changes in angles= ([\d.]+) degrees; and in offsets= ([\d.]+) Angstroms \(no gain for (\d+) iter\)', blk)
        if m: d['d_angles_deg'], d['d_offsets_A'], d['no_hidden_gain'] = float(m.group(1)), float(m.group(2)), int(m.group(3))
        m = re.search(r'Estimated accuracy angles= ([\d.]+) degrees; offsets= ([\d.]+)', blk)
        if m: d['acc_angles_deg'], d['acc_offsets_A'] = float(m.group(1)), float(m.group(2))
        m = re.search(r'Angular step= ([\d.]+) degrees; local searches= (\w+)', blk)
        if m: d['next_angular_step'], d['next_local'] = float(m.group(1)), m.group(2) == 'true'
        out[it] = d
    return out


def postprocess(run_dir, it, out_dir, mask, angpix):
    h1 = Path(run_dir) / ('run_it%03d_half1_class001.mrc' % it)
    d = Path(out_dir) / ('it%03d' % it)
    (d / 'pp').mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, LD_LIBRARY_PATH='/opt/cuda/current/lib64:' + os.environ.get('LD_LIBRARY_PATH', ''))
    with open(d / 'pp' / 'log.txt', 'w') as log:
        rc = subprocess.call([PP, '--mask', mask, '--i', str(h1), '--o', str(d / 'pp' / 'postprocess'),
                              '--angpix', str(angpix), '--adhoc_bfac', '0'], stdout=log, stderr=subprocess.STDOUT, env=env)
    if rc != 0:
        return it, {'pp_error': rc}
    m = fsc_metrics(d)
    return it, {'fsc0143_A': m.get('masked_0143'), 'fsc05_A': m.get('masked_05'), 'mean_fsc_60_120': m.get('mean_fsc_60_120')}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('run_dir'); ap.add_argument('out_dir')
    ap.add_argument('--mask', required=True); ap.add_argument('--angpix', type=float, required=True)
    ap.add_argument('--jobs', type=int, default=8)
    ap.add_argument('--run-log', default=None)
    a = ap.parse_args()
    R = Path(a.run_dir); O = Path(a.out_dir); O.mkdir(parents=True, exist_ok=True)
    its = sorted(int(re.search(r'it(\d+)', f).group(1)) for f in glob.glob(str(R / 'run_it0*_half1_class001.mrc')))
    logs = log_blocks(a.run_log or (R.parent / 'run.log'))
    with cf.ThreadPoolExecutor(a.jobs) as ex:
        sig = dict(ex.map(lambda it: postprocess(R, it, O, a.mask, a.angpix), its))
    rows, prev_t = [], None
    for it in its:
        opt, smp, mdl = (R / ('run_it%03d_%s.star' % (it, k)) for k in ('optimiser', 'sampling', 'half1_model'))
        t = os.path.getmtime(R / ('run_it%03d_half1_class001.mrc' % it))
        row = {'iter': it,
               'healpix_order': int(star_value(smp, 'rlnHealpixOrder')),
               'offset_range_A': float(star_value(smp, 'rlnOffsetRange')),
               'offset_step_A': float(star_value(smp, 'rlnOffsetStep')),
               'current_image_size': int(float(star_value(mdl, 'rlnCurrentImageSize') or 0)),
               'model_resolution_A': float(star_value(mdl, 'rlnCurrentResolution') or 'nan'),
               'dt_s': None if prev_t is None else round(t - prev_t, 1)}
        prev_t = t
        row.update(logs.get(it, {}))
        row.update(sig.get(it, {}))
        # Shells 60-120 (mean FSC band) are only inside the active Fourier support if current_image_size > 240.
        row['band_in_support'] = row['current_image_size'] > 240
        rows.append(row)
    (O / 'trajectory.json').write_text(json.dumps(rows, indent=1))
    cols = ['iter', 'healpix_order', 'offset_step_A', 'current_image_size', 'dt_s', 'log_resolution_A', 'no_resol_gain',
            'd_angles_deg', 'no_hidden_gain', 'acc_angles_deg', 'fsc0143_A', 'fsc05_A', 'mean_fsc_60_120', 'band_in_support']
    fmt = lambda v: '—' if v is None else (f'{v:.4g}' if isinstance(v, float) else str(v))
    lines = ['| ' + ' | '.join(cols) + ' |', '|' + '---|' * len(cols)]
    lines += ['| ' + ' | '.join(fmt(r.get(c)) for c in cols) + ' |' for r in rows]
    (O / 'trajectory.md').write_text('\n'.join(lines) + '\n')
    print('\n'.join(lines))


if __name__ == '__main__':
    main()
