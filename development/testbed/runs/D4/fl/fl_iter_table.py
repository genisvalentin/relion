#!/usr/bin/env python3
"""Per-iteration table for D4 N2/FL arms.
Usage: fl_iter_table.py --trunk TRUNK_DIR --n2 N2_DIR --g G NAME=ARM_DIR:KIND ...
KIND in {trunk, it003, fl}
Columns: iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source
"""
import argparse, glob, os, re


def star_value(path, key):
    for line in open(path):
        if line.startswith('_' + key):
            return line.split()[1]
    return None


def order(run, it):
    p = f'{run}/run_it{it:03d}_sampling.star'
    v = star_value(p, 'rlnHealpixOrder') if os.path.exists(p) else None
    return int(v) if v is not None else None


def wall_start(d):
    log = open(f'{d}/run.log', errors='replace').read()
    w = float(re.search(r'^WALL_SECONDS (\S+)', log, re.M).group(1))
    return os.path.getmtime(f'{d}/run.log') - w, w


def own_rows_from(d, ckpt, first_label='own (includes restart start-up)'):
    run = f'{d}/run'
    its = sorted(int(re.search(r'it(\d+)_half1_model', p).group(1))
                 for p in glob.glob(f'{run}/run_it*_half1_model.star')
                 if not os.path.islink(p))
    its = [i for i in its if i > ckpt]
    t0, w = wall_start(d)
    prev = t0
    out = []
    for idx, i in enumerate(its):
        p = f'{run}/run_it{i:03d}_half1_model.star'
        t = os.path.getmtime(p)
        src = first_label if idx == 0 else 'own'
        out.append((i, float(star_value(p, 'rlnCurrentResolution')), order(run, i), t - prev, src))
        prev = t
    fm = f'{run}/run_model.star'
    if os.path.exists(fm):
        t = os.path.getmtime(fm)
        last_i = its[-1] if its else ckpt
        out.append(('final', float(star_value(fm, 'rlnCurrentResolution')), order(run, last_i),
                    t - prev, f'own (final joined iteration {last_i + 1})'))
    return out, w


def trunk_all_rows(trunk_dir):
    run = f'{trunk_dir}/run'
    its = sorted(int(re.search(r'it(\d+)_half1_model', p).group(1)) for p in glob.glob(f'{run}/run_it*_half1_model.star'))
    t0, w = wall_start(trunk_dir)
    prev = t0
    out = []
    for i in its:
        p = f'{run}/run_it{i:03d}_half1_model.star'
        t = os.path.getmtime(p)
        out.append((i, float(star_value(p, 'rlnCurrentResolution')), order(run, i), t - prev, 'trunk'))
        prev = t
    fm = f'{run}/run_model.star'
    if os.path.exists(fm):
        t = os.path.getmtime(fm)
        out.append(('final', float(star_value(fm, 'rlnCurrentResolution')), order(run, its[-1]),
                    t - prev, f'trunk (final joined iteration {its[-1] + 1})'))
    return out, w


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--trunk', required=True)
    ap.add_argument('--n2', required=True)
    ap.add_argument('--g', type=int, required=True)
    ap.add_argument('arms', nargs='+')
    a = ap.parse_args()

    tr_rows, _ = trunk_all_rows(a.trunk)
    tr_prefix = [r for r in tr_rows if r[0] != 'final' and r[0] <= 3]
    n2_own, n2_w = own_rows_from(a.n2, 3)
    n2_prefix_4_g = [r[:4] + ('N2 prefix',) for r in n2_own if r[0] != 'final' and r[0] <= a.g]
    n2_suffix_g = sum(r[3] for r in n2_own if r[0] == 'final' or r[0] > a.g)

    for spec in a.arms:
        lhs, kind = spec.rsplit(':', 1)
        name, d = lhs.split('=', 1)
        if kind == 'trunk':
            R, w = tr_rows, wall_start(d)[1]
            hdr_note = f'launcher WALL_SECONDS {w}; full native trunk'
        elif kind == 'it003':
            own, w = own_rows_from(d, 3)
            R = tr_prefix + own
            own_sum = sum(r[3] for r in own)
            extra = f'; suffix from it{a.g:03d} = {n2_suffix_g:.1f} s' if os.path.abspath(d) == os.path.abspath(a.n2) else ''
            hdr_note = f'launcher WALL_SECONDS {w}; sum of own iteration rows {own_sum:.1f} s; iterations 0–3 from trunk{extra}'
        elif kind == 'fl':
            own, w = own_rows_from(d, a.g)
            R = tr_prefix + n2_prefix_4_g + own
            own_sum = sum(r[3] for r in own)
            hdr_note = (f'launcher WALL_SECONDS {w} (suffix from it{a.g:03d}, vs N2 suffix {n2_suffix_g:.1f} s); '
                        f'sum of own iteration rows {own_sum:.1f} s; iterations 0–3 from trunk, 4–{a.g} from N2 prefix')
        else:
            raise SystemExit(f'unknown kind {kind}')

        print(f'### {name}\n\n{hdr_note}\n')
        print('| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |')
        print('|---|---|---|---|---|')
        for i, res, o, dt, src in R:
            print(f'| {i} | {res:.3f} | {o if o is not None else "–"} | {dt:.1f} | {src} |')
        print()
