#!/usr/bin/env python3
"""cls_floor.py RUN_A RUN_B [ITER] - compare two 3D-classification runs (same particles):
class assignment agreement after the best class permutation, occupancies, per-class resolution, and rel-RMS between
matched class maps. Used for I95 floors (CPU vs CPU) and GPU-vs-CPU gates."""
import itertools, pathlib, sys
import numpy as np


def star_loop(path, block):
    lines = open(path).read().split('\n')
    i = next(k for k, l in enumerate(lines) if l.strip() == block)
    cols, rows, k = [], [], i + 1
    while not lines[k].startswith('loop_'):
        k += 1
    k += 1
    while lines[k].startswith('_'):
        cols.append(lines[k].split()[0]); k += 1
    while k < len(lines) and lines[k].strip() and not lines[k].startswith('data_'):
        rows.append(lines[k].split()); k += 1
    return cols, rows


def classes(run, it):
    cols, rows = star_loop(f'{run}/run_it{it:03d}_data.star', 'data_particles')
    ni, nc = cols.index('_rlnImageName'), cols.index('_rlnClassNumber')
    return {r[ni]: int(r[nc]) for r in rows}


def model(run, it):
    cols, rows = star_loop(f'{run}/run_it{it:03d}_model.star', 'data_model_classes')
    return [(float(r[cols.index('_rlnClassDistribution')]), float(r[cols.index('_rlnEstimatedResolution')])) for r in rows]


def mrc(path):
    with open(path, 'rb') as f:
        h = np.frombuffer(f.read(1024), dtype=np.int32)
        nx, ny, nz, mode = h[0], h[1], h[2], h[3]
        ext = int(h[23])
        f.seek(1024 + ext)
        return np.frombuffer(f.read(), dtype=np.float32 if mode == 2 else np.float32).reshape(nz, ny, nx).astype(np.float64)


a, b = sys.argv[1], sys.argv[2]
it = int(sys.argv[3]) if len(sys.argv) > 3 else 25
ca, cb = classes(a, it), classes(b, it)
keys = sorted(set(ca) & set(cb))
K = max(max(ca.values()), max(cb.values()))
M = np.zeros((K, K), int)
for k in keys:
    M[ca[k] - 1, cb[k] - 1] += 1
best = max(itertools.permutations(range(K)), key=lambda p: sum(M[i, p[i]] for i in range(K)))
agree = sum(M[i, best[i]] for i in range(K))
ma, mb = model(a, it), model(b, it)
print(f"{pathlib.Path(a).name} vs {pathlib.Path(b).name} it{it}: n={len(keys)} agreement {agree}/{len(keys)} = {100*agree/len(keys):.2f}% "
      f"(perm {[p+1 for p in best]})")
for i in range(K):
    j = best[i]
    va, vb = mrc(f'{a}/run_it{it:03d}_class{i+1:03d}.mrc'), mrc(f'{b}/run_it{it:03d}_class{j+1:03d}.mrc')
    rel = np.sqrt(np.mean((va - vb) ** 2)) / np.sqrt(np.mean(va ** 2))
    print(f"  class {i+1}<->{j+1}: occupancy {ma[i][0]:.4f} / {mb[j][0]:.4f}  res {ma[i][1]:.2f} / {mb[j][1]:.2f} A  "
          f"particles {M[i].sum()} / {M[:, j].sum()}  map rel-RMS {rel:.3e}")
