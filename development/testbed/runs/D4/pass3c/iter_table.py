#!/usr/bin/env python3
"""Per-iteration table for D4 pass-3c arms (trunk / --continue forks).
Usage: iter_table.py [--ckpt 3] NAME=ARM_DIR ...
Columns: iteration, FSC resolution = rlnCurrentResolution of run_itNNN_half1_model.star (the gold-standard auto-refine
resolution RELION uses for the schedule; final joined row: run_model.star), healpix order (run_itNNN_sampling.star /
inventory), wall s = mtime(run_itNNN_half1_model.star) - mtime(previous iteration's half1_model.star). Start of the
first own iteration = launcher start = mtime(run.log) - WALL_SECONDS (so it includes MPI/data startup). Final joined
row = mtime(run_model.star) - mtime(last run_itNNN_half1_model.star). For forks, iterations 0..ckpt are the trunk's
(symlinks) and are shown with the trunk's wall times, marked "trunk".
"""
import sys, os, re, glob, argparse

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

def rows(d, trunk=None, ckpt=3):
    run = f'{d}/run'
    its = sorted(int(re.search(r'it(\d+)_half1_model', p).group(1)) for p in glob.glob(f'{run}/run_it*_half1_model.star'))
    t0, w = wall_start(d)
    out = []
    if trunk:
        for r in rows(trunk):
            if r[0] != 'final' and r[0] <= ckpt:
                out.append(r[:4] + ('trunk',))
        own = [i for i in its if i > ckpt]
    else:
        own = its
    prev = t0
    for i in own:
        p = f'{run}/run_it{i:03d}_half1_model.star'; t = os.path.getmtime(p)
        out.append((i, float(star_value(p, 'rlnCurrentResolution')), order(run, i), t - prev, 'own')); prev = t
    fm = f'{run}/run_model.star'
    if os.path.exists(fm):
        t = os.path.getmtime(fm)
        out.append(('final', float(star_value(fm, 'rlnCurrentResolution')), order(run, own[-1]) if own else None,
                    t - prev, 'own (final joined iteration %d)' % (own[-1] + 1)))
    return out

if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('--ckpt', type=int, default=3)
    ap.add_argument('--trunk'); ap.add_argument('arms', nargs='+'); a = ap.parse_args()
    for spec in a.arms:
        name, d = spec.split('=', 1)
        cont = os.path.islink(f'{d}/run/run_it000_optimiser.star')
        R = rows(d, a.trunk if cont else None, a.ckpt)
        t0, w = wall_start(d)
        own = sum(r[3] for r in R if r[4] != 'trunk')
        print(f'### {name}\n\nlauncher WALL_SECONDS {w}; sum of own iteration rows {own:.1f} s'
              + (f'; iterations 0–{a.ckpt} from trunk' if cont else '') + '\n')
        print('| iteration | FSC resolution Å (rlnCurrentResolution) | healpix order | wall s | source |')
        print('|---|---|---|---|---|')
        for i, res, o, dt, src in R:
            print(f'| {i} | {res:.3f} | {o if o is not None else "–"} | {dt:.1f} | {src} |')
        print()
