#!/usr/bin/env python3
"""Replay captured G3 or L5 fine calls with Euler matrices and translations regenerated."""
import argparse
import json
from pathlib import Path
import re
import shlex
import struct
import subprocess


import numpy as np

from replay_diff2 import ada_texture, compare, passes
from replay_fine import array
from replay_orientations import complete_children, orientation_slots, sample_global
from replay_translations import from_sampling_star, sample_args

HERE = Path(__file__).resolve().parent
CASES = ((250, 'fine-diff2-v1'), (700, 'fine-diff2-ada-700'), (480, 'fine-diff2-ada-480'))


def magnification(args, pixel, box, model_pixel, model_box):
    ref = Path(args[args.index('--ref') + 1])
    with ref.open('rb') as inp:
        nx, ny, nz, _, _, _, _, mx, _, _, cell_x = struct.unpack('<10if', inp.read(44))
    if not (nx == ny == nz == mx == model_box == box and cell_x > 0):
        raise ValueError('only a fresh unresized cubic MRC reference is supported')
    ref_pixel = float(args[args.index('--ref_angpix') + 1]) if '--ref_angpix' in args else cell_x / mx
    if abs(ref_pixel - model_pixel) > .00000051 or abs(pixel - ref_pixel) > .001:
        raise ValueError('inconsistent model header, STAR or reference pixel size')
    return box * pixel / (model_box * ref_pixel)


def recover(helper, folder, first, seed_replay, local=False, coarse_only=False):
    sampling, pixel, box, order = sample_args(folder)[1::2]
    sampling = Path(sampling)
    phase = from_sampling_star(sampling, float(pixel), int(box), int(order))
    model = (folder/'run/run_it001_model.star').read_text().split('data_model_classes', 1)[0]

    def field(name):
        value, = re.findall(rf'^_rln{name}\s+(\S+)\s*$', model, re.M)
        return value

    if (field('NrBodies'), field('NrClasses'), field('OrientationalPriorMode')) != ('1', '1', str(int(local))):
        raise ValueError(f'{folder}: mismatched single-body orientation grid')
    optimiser = (folder/'run/run_it001_optimiser.star').read_text()
    invocation = optimiser.splitlines()[1]
    args = shlex.split(invocation.removeprefix('# '))
    scale = magnification(args, float(pixel), int(box), float(field('PixelSize')), int(field('OriginalImageSize')))
    seed = None
    if seed_replay:
        if '--continue' in invocation or not re.search(r'^_rlnCurrentIteration\s+1\s*$', optimiser, re.M):
            raise ValueError('seed replay is limited to fresh iteration-1 runs')
        seed, = (int(x) for x in re.findall(r'^_rlnRandomSeed\s+(\d+)\s*$', optimiser, re.M))
    if local:
        if any(x in args for x in ('--auto_refine', '--bimodal_psi', '--helix', '--keep_angular_priors_fixed')):
            raise ValueError('not the supported fresh serial local-prior search')
        particles = Path(args[args.index('--i')+1])
        sigma = float(args[args.index('--sigma_ang')+1])
    if coarse_only:
        phase = from_sampling_star(sampling, float(pixel), int(box), 0)
    files = sorted((folder/('coarse' if coarse_only else 'fine')).glob('r*_it*_h*_p*.json'))
    if sorted(int(f.stem.rsplit('_p', 1)[1]) for f in files) != list(range(first, first+8)):
        raise ValueError(f'{folder}: unexpected particle inventory')
    for f in files:
        try:
            meta = json.loads(f.read_text())
            p = f.with_suffix('')
            d, psi, t = (meta[k] for k in ('directions', 'psi', 'translations'))
            particle = int(f.stem.rsplit('_p', 1)[1])
            prior = (particles, particle, sigma) if local else None
            if coarse_only:
                # Nonzero-prior selection has no holes on these K=1 fixtures;
                # regenerate the entire orientation-translation product in order.
                parents = np.arange(d * psi, dtype=np.uint64)
                # Bundle-precomputed NOPRIOR CUDA plan supplies no left scale
                # matrix; the on-the-fly local plan does. Fine always applies it.
                coarse_scale = scale if local else 1.
                coords, perturb = sample_global(helper, sampling, 0, coarse_scale, d, psi, parents, 1, seed, prior)
                if not np.array_equal(parents, array(p, 'coarse-orient.u64', '<u8', len(parents))):
                    raise ValueError('coarse orientation inventory/order differs')
                gpu = array(p, 'euler.f32', '<f4', len(parents)*9).reshape(-1, 9)
                xy = np.column_stack([array(p, f't{axis}.f32', '<f4', t) for axis in ('x', 'y')])
                if phase.shape != xy.shape:
                    raise ValueError('coarse translation inventory differs')
                ee, te = float(np.max(np.abs(coords-gpu))), float(np.max(np.abs(phase-xy)))
                yield dict(call=f.stem, angles=len(coords), perturbation=perturb, euler_error=ee, phase_error=te,
                           pass_gate=ee <= 2e-6 and te <= 1e-6)
                continue
            if meta['local_prior'] != local:
                raise ValueError('wrong local-prior dispatch')
            oc, tc = meta['rot_children'], meta['trans_children']
            coarse = folder/'coarse'
            ids = array(p, 'hidden.u64', '<u8', meta['count'])
            mask = array(coarse/p.name, 'significant.u8', 'u1', d*psi*t)
            if not complete_children(mask, oc, tc, ids):
                raise ValueError('fine children do not exactly expand the parent mask')
            parents, slots = orientation_slots(mask, t, oc, tc, ids)
            if not np.array_equal(slots, array(p, 'scoring-rot.u64', '<u8', meta['count'])):
                raise ValueError('regenerated slot order does not match captured candidate slots')
            matrices, perturb = sample_global(helper, sampling, int(order), scale, d, psi, parents, oc, seed, prior)
            r = compare(f, coarse, ada_texture, phase, matrices)
            yield dict(r, angles=len(matrices), perturbation=perturb, pass_gate=passes(r))
        except (ValueError, subprocess.CalledProcessError) as exc:
            yield dict(call=f.stem, pass_gate=False, error=str(exc))


def main(out, helper, seed_replay, local=False, coarse_only=False):
    out.mkdir(exist_ok=False)
    fixture = 'L5' if local else 'G3'
    cases = [(first, HERE/'coarse-scoring-qual'/fixture/str(first)) for first in (112, 640)] if coarse_only else [
        (first, HERE/path/fixture) for first, path in CASES]
    rows = [dict(row, first=first) for first, path in cases
            for row in recover(helper.resolve(), path, first, seed_replay, local, coarse_only)]
    (out/'calls.json').write_text(json.dumps(rows, indent=2) + '\n')
    scored = [r for r in rows if 'euler_error' in r]
    failed = [r for r in rows if not r['pass_gate']]
    report = dict(calls=len(rows), matrices=sum(r['angles'] for r in scored), failed=failed,
                  perturbations=sorted({r['perturbation'] for r in scored}),
                  max_euler_error=max((r['euler_error'] for r in scored), default=None),
                  max_phase_error=max((r['phase_error'] for r in scored), default=None))
    if not coarse_only:
        report.update(max_score_error=max((r['score_err'] for r in scored), default=None),
                      max_pmax_error=max((abs(r['pmax']-r['pred_pmax']) for r in scored), default=None),
                      min_jaccard=min((r['jaccard'] for r in scored), default=None))
    print(json.dumps(report, indent=2))
    (out/'summary.json').write_text(json.dumps(report, indent=2) + '\n')
    if failed or len(rows) != (16 if coarse_only else 24):
        raise SystemExit(1)
    print(f'I07_{"LOCAL" if local else "GLOBAL"}_{"COARSE" if coarse_only else "FINE"}_ORIENTATION_REPLAY_PASS')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('out', type=Path)
    p.add_argument('helper', type=Path)
    p.add_argument('--seed-replay', action='store_true')
    p.add_argument('--local', action='store_true')
    p.add_argument('--coarse', action='store_true')
    args = p.parse_args()
    main(args.out, args.helper, args.seed_replay or args.local or args.coarse, args.local, args.coarse)
