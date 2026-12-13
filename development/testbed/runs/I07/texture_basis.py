#!/usr/bin/env python3
"""Measure the eight packed CUDA texture coefficients with basis volumes."""
import argparse
import json
from pathlib import Path
import subprocess
import numpy as np
from replay_diff2 import ada_texture


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('probe', type=Path)
    p.add_argument('out', type=Path)
    p.add_argument('--verify-ada', action='store_true')
    q = p.parse_args()
    q.out.mkdir(exist_ok=False)
    if q.verify_ada:
        # Unseen seed, clamp regions, and exact half-quantum / carry values.
        edges = np.array([-128, -0.5, 0, .5, 127.5, 128, 255.5, 256, 384.])/256
        ties = np.stack(np.meshgrid(edges, edges, edges), axis=-1).reshape(-1, 3)
        random = np.random.default_rng(7613).uniform(-.5, 1.5, (30000, 3))
        points = np.concatenate((random, ties)).astype('<f4')
    else:
        points = np.random.default_rng(103).uniform(0., 1., (20000, 3)).astype('<f4')
    xyz = q.out/'points.f32'
    points.tofile(xyz)
    results, predictions = [], []
    for i in range(4):
        texels = np.zeros((8, 2), dtype='<f4')
        texels[2*i, 0] = texels[2*i+1, 1] = 1
        grid, weights = q.out/f'grid{i}.f32', q.out/f'out{i}.f32'
        texels.tofile(grid)
        subprocess.run([q.probe.resolve(), '2', '2', '2', str(len(points)), grid, xyz, weights], check=True)
        results.append(np.fromfile(weights, '<f4').reshape(-1, 2))
        if q.verify_ada:
            predictions.append(ada_texture(texels.reshape(2, 2, 2, 2), points))
    got = np.column_stack(results).astype(np.float64)
    if q.verify_ada:
        delta = got - np.column_stack(predictions)
        failed = np.any(delta != 0, axis=1)
        print(json.dumps(dict(samples=len(points), random=len(random), edge=len(ties), basis_coefficients=got.size,
                              different=int(np.count_nonzero(delta)), failed_points=int(failed.sum()),
                              max_error=float(np.abs(delta).max()), sum_error=float(np.abs(got.sum(axis=1)-1).max()),
                              first_failed=points[failed][:10].tolist()), indent=2), flush=True)
        if np.any(failed):
            raise SystemExit('Hardware texture basis did not exactly match the Ada model')
        return
    coords = (points+np.float32(.5)).astype(np.float64)-.5
    corners = np.array([(i, j, k) for k, j, i in np.ndindex(2, 2, 2)], dtype=bool)
    report = dict(samples=len(points), min=float(got.min()), sum_err=float(abs(got.sum(axis=1)-1).max()))
    for mode, ci in [('rounded8', np.rint(coords*256)), ('floor8', np.floor(coords*256))]:
        base = np.where(corners[None, ...], ci[:, None, :], 256-ci[:, None, :])
        ideal = (base/256).prod(axis=2)
        prefix, last = base[:, :, :2].prod(axis=2), base[:, :, 2]
        candidates = {mode:ideal}
        for bits in range(7, 17):
            n = 2**bits
            for name, qt in [('round',np.rint),('floor',np.floor),('floorhalf',lambda a:np.floor(a+.5))]:
                candidates[f'{mode}/xy-{name}{bits}'] = (qt(prefix/65536*n)/n)*(last/256)
                candidates[f'{mode}/xyz-{name}{bits}'] = qt(ideal*n)/n
                yz = base[:, :, 1:].prod(axis=2)
                candidates[f'{mode}/yz-{name}{bits}'] = (qt(yz/65536*n)/n)*(base[:,:,0]/256)
        errors = []
        for name, est in candidates.items():
            diff = np.abs(est-got)
            errors.append((float(np.sqrt((diff**2).mean())), name, int(np.count_nonzero(diff)), float(diff.max())))
        report[mode] = sorted(errors)[:8]
    report['lattices'] = {n: int(np.count_nonzero(got*2**n != np.rint(got*2**n))) for n in (8,9,12,16,24)}
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
