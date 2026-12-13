"""Join a rebuilt global Euler matrix grid to existing fine-score captures."""
from pathlib import Path
import subprocess

import numpy as np


def complete_children(mask, oc, tc, ids):
    children = oc * tc
    expected = np.flatnonzero(mask).astype(np.uint64)[:, None] * children + np.arange(children, dtype=np.uint64)
    return np.array_equal(np.sort(ids), expected.ravel())


def orientation_slots(mask, nt, oc, tc, ids):
    if min(nt, oc, tc) <= 0 or mask.size % nt or ids.size == 0 or np.any(mask > 1):
        raise ValueError('invalid orientation grid')
    coarse_id = ids // (oc * tc)
    if np.any(coarse_id >= mask.size) or not mask[coarse_id].all():
        raise ValueError('fine candidate of unselected coarse parent')
    parents = np.flatnonzero(mask.reshape(-1, nt).any(axis=1))
    slots = np.searchsorted(parents, coarse_id // nt) * oc + (ids // tc % oc).astype(np.intp)
    return parents, slots


def sample_global(helper: Path, sampling: Path, order, scale, dirs, psi, parents, children, seed=None, local=None):
    pairs = ''.join(f'{i // psi} {i % psi}\n' for i in parents)
    args = [helper, sampling, str(order), str(scale)]
    if seed is not None:
        args.append(str(seed))
    if local is not None:
        if seed is None:
            raise ValueError('fresh local replay requires the seed')
        args.extend(str(value) for value in local)
    p = subprocess.run(args, input=pairs, text=True,
                       capture_output=True, check=True)
    header, *rows = p.stdout.splitlines()
    nd, npsi, perturb = header.split()
    if [int(nd), int(npsi)] != [dirs, psi]:
        raise ValueError(f'regenerated grid dimensions {(nd, npsi)} differ from receipt {(dirs, psi)}')
    matrix = np.loadtxt(rows, dtype='<f4', ndmin=2)
    if matrix.shape != (parents.size*children, 9) or not np.isfinite(matrix).all():
        raise ValueError('regenerated orientation sizes or values are invalid')
    return matrix, float(perturb)
