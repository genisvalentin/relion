#!/usr/bin/env python3
"""Delete bulky intermediate outputs from testbed runs while keeping every receipt and every input.

usage: clean_runs.py [--apply] [--keep-sqlite] [--min-free-gb N] [--vault DIR] PATH [PATH ...]

PATH may be a run directory, a campaign directory or the whole runs/ tree. Without --apply it only reports.
Harnesses call it on every finished run (census.py, l3.py; KEEP_OUTPUTS=1 skips that). --keep-sqlite keeps nsys
sqlite exports for a trace analysis that runs after the campaign (sweep the campaign afterwards without it).
--min-free-gb N only checks that the testbed disk has N GB free (exit 1 otherwise) and deletes nothing.

Deleted (bulky, reproducible intermediates): *.mrc, *.mrcs, *.sqlite, *.nsys-rep, *.qdstrm, *.bild, *_data.star,
per-iteration model and sampling STARs (run_itNNN[_halfN]_model.star, run_itNNN_sampling.star), core files and every
RELION scratch directory named tmp/. Per-iteration optimiser STARs stay: their mtimes are the update-wall receipts.

Always kept:
  - every path named in a vault note's `artifact_paths` (Experiments/ and Issues/ of --vault),
  - every file listed in an input manifest (*.sha256 whose name does not mention exe/executable/binar/build/installed/
    source: inputs, restart, checkpoints, ...),
  - everything under fixtures/, datasets/ and any directory that contains a file named KEEP (replay/restart sources:
    put the reason in the file),
  - small receipts (json, logs, csv, optimiser/model/sampling STARs, argv, summaries) because they never match.
"""
import argparse, glob, os, re, shutil, sys

T = '/opt/relion-opt-tools/testbed'
PAT = re.compile(r'(\.mrc|\.mrcs|\.sqlite|\.nsys-rep|\.qdstrm|\.bild|_data\.star)$|^core(\.\d+)?$'
                 r'|_it\d+(_half[12])?_model\.star$|_it\d+_sampling\.star$')
EXE = re.compile(r'(exe|executable|binar|build|installed|source)')


def protected_set(vault):
    prot = set()
    for f in glob.glob(os.path.join(vault, '**', '*.md'), recursive=True):
        s = open(f, errors='replace').read()
        m = re.search(r'^artifact_paths:\s*\[(.*?)\]\s*$', s, re.M)
        if m:
            prot.update(os.path.normpath(os.path.join(T, p)) for p in re.findall(r'"([^"]+)"', m.group(1)))
    for man in glob.glob(os.path.join(T, '**', '*.sha256'), recursive=True):
        if EXE.search(os.path.basename(man)):
            continue
        base = os.path.dirname(man)
        for line in open(man, errors='replace'):
            parts = line.strip().split(None, 1)
            if len(parts) == 2:
                p = parts[1].lstrip('*')
                prot.add(os.path.normpath(p if os.path.isabs(p) else os.path.join(base, p)))
    return prot


def keep_dir(root, keep_roots):
    return any(root == k or root.startswith(k + os.sep) for k in keep_roots)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--apply', action='store_true')
    ap.add_argument('--keep-sqlite', action='store_true')
    ap.add_argument('--min-free-gb', type=float)
    ap.add_argument('--vault', default='/workspace/projects/RELION-opt/RELION-CUDA-Development')
    ap.add_argument('paths', nargs='*')
    a = ap.parse_args()
    if a.min_free_gb is not None:
        free = shutil.disk_usage(T).free / 1e9
        print(f'free on testbed disk: {free:.0f} GB (need {a.min_free_gb:.0f})')
        return 0 if free >= a.min_free_gb else 1
    assert a.paths, 'no PATH given'
    prot = protected_set(a.vault)
    keep_roots = [os.path.join(T, 'fixtures'), os.path.join(T, 'datasets')]
    for k in glob.glob(os.path.join(T, '**', 'KEEP'), recursive=True):
        keep_roots.append(os.path.dirname(k))
    nfile = nbytes = ndir = 0
    for top in a.paths:
        top = os.path.abspath(top)
        for root, dirs, files in os.walk(top, topdown=True):
            if keep_dir(root, keep_roots):
                dirs[:] = []
                continue
            for d in list(dirs):
                p = os.path.join(root, d)
                if d == 'tmp' and not keep_dir(p, keep_roots) and not any(q == p or q.startswith(p + os.sep) for q in prot):
                    sz = sum(os.path.getsize(os.path.join(r, f)) for r, _, fs in os.walk(p) for f in fs
                             if not os.path.islink(os.path.join(r, f)))
                    ndir += 1
                    nbytes += sz
                    if a.apply:
                        shutil.rmtree(p, ignore_errors=True)
                    dirs.remove(d)
            for fn in files:
                p = os.path.join(root, fn)
                if not PAT.search(fn) or p in prot or os.path.islink(p) or (a.keep_sqlite and fn.endswith('.sqlite')):
                    continue
                try:
                    sz = os.lstat(p).st_size
                except FileNotFoundError:
                    continue
                nfile += 1
                nbytes += sz
                if a.apply:
                    os.remove(p)
    verb = 'deleted' if a.apply else 'would delete'
    print(f'{verb}: {nfile} files and {ndir} tmp dirs, {nbytes / 1e9:.1f} GB')


if __name__ == '__main__':
    sys.exit(main())
