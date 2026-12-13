#!/usr/bin/env python3
"""I90 S0: does a smaller, body-centred box change a local refinement of the SSU head? Stock tools, no code change.

usage: s0.py OUT [--boxes 288,232,208] [--order 288a,232,208,288b] [--np 7]
Run from the testbed root under the bench and GPU locks (runs/I90/queue-s0.sh).

Inputs (FIX-RIB-MB6K v3, runs/I62/baseline-288-r3/native-a): the final multi-body optimiser (run_optimiser.star), the head
map run_body003.mrc and the head mask fixture-288-r2/mask_ssu_head.mrc.
Per box N:
  1. relion_particle_subtract_mpi (V11-Ada install) keeps the head: --mask head --recenter_on_mask --new_box N. RELION picks
     the body that overlaps the mask most (the head) and writes its poses; the particles are re-centred on the
     projected centre of mass (COM) of the mask.
  2. The head map and mask are shifted by minus that COM (as printed by particle_subtract) and windowed to N.
  3. relion_refine_mpi (INT18, n3 j2, same flags for every box): local auto-refine from the head poses.
  4. relion_postprocess of the final halves with the windowed mask (pinned I62 flags) and tools/fsc_metrics.
Refinement order 288a, 232, 208, 288b: 288b repeats 288a (same seed) and gives the run-to-run floor for poses and FSC.
Results: OUT/summary.json (FSC crossings, iterations, wall, per-iteration times, pose differences against 288a).
Large intermediates (subtracted stacks, per-iteration maps) are deleted after scoring.
"""
import argparse, json, math, os, re, shutil, subprocess, sys, time
from pathlib import Path

import numpy as np

T = Path('/opt/relion-opt-tools/testbed')
sys.path.insert(0, str(T / 'tools'))
from fsc_metrics import measure  # noqa: E402
from starfile_np import read_star  # noqa: E402

NAT = T / 'runs/I62/baseline-288-r3/native-a'
FIX = T / 'runs/I62/fixture-288-r2'
HEAD_MASK = FIX / 'mask_ssu_head.mrc'
HEAD_MAP = NAT / 'run_body003.mrc'
TOOLS = T / 'builds/V11-Ada/install/bin'
REFINE = T / 'builds/INT18/bin/relion_refine_mpi'
ANGPIX = '1.675'
REFINE_FLAGS = ['--ini_high', '15', '--dont_combine_weights_via_disc', '--pool', '10', '--pad', '2', '--ctf',
                '--particle_diameter', '230', '--flatten_solvent', '--zero_mask', '--solvent_correct_fsc',
                '--oversampling', '1', '--healpix_order', '4', '--auto_local_healpix_order', '4',
                '--offset_range', '2.4', '--offset_step', '1.2', '--sym', 'C1', '--low_resol_join_halves', '40',
                '--norm', '--scale', '--j', '2', '--gpu', '0', '--auto_refine', '--split_random_halves',
                '--random_seed', '90', '--auto_iter_max', '25']


def env():
    e = {k: v for k, v in os.environ.items() if not k.startswith('RELION_') and k not in (
        'CUDA_DISABLE_PTX_JIT', 'CUDA_FORCE_PTX_JIT', 'CUDA_CACHE_PATH', 'CUDA_LAUNCH_BLOCKING')}
    e['LD_LIBRARY_PATH'] = '/opt/cuda/current/lib64:' + e.get('LD_LIBRARY_PATH', '')
    # I90_RELION_ENV='K=V,K=V' (harness variable, not RELION_*): RELION settings for every step of a campaign, e.g.
    # RELION_D2C_TEX2=0 (I91: drop the K1 projector copy, bitwise-neutral) for 288 px refinements on the 8 GB GPU
    for kv in filter(None, os.environ.get('I90_RELION_ENV', '').split(',')):
        k, v = kv.split('=', 1)
        assert k.startswith('RELION_'), k
        e[k] = v
    return e


def run(argv, log, cwd, timeout):
    with open(log, 'wb') as f:
        t0 = time.monotonic()
        subprocess.run(argv, cwd=cwd, stdout=f, stderr=subprocess.STDOUT, env=env(), check=True, timeout=timeout)
        return time.monotonic() - t0


def save(p, x):
    Path(p).write_text(json.dumps(x, indent=2) + '\n')


def subtract(out, n, nproc):
    d = out / f'sub-{n}'
    d.mkdir()
    argv = ['mpirun', '--allow-run-as-root', '-n', str(nproc), str(TOOLS / 'relion_particle_subtract_mpi'),
            '--i', str(NAT / 'run_optimiser.star'), '--mask', str(HEAD_MASK), '--recenter_on_mask', '--new_box', str(n),
            '--o', str(d) + '/']
    save(d / 'argv.json', argv)
    wall = run(argv, d / 'run.log', FIX, 7200)
    log = (d / 'run.log').read_text(errors='replace')
    m = re.search(r're-centred on projections of 3D-coordinate: \(([-0-9.e]+) , ([-0-9.e]+) , ([-0-9.e]+)\)', log)
    assert m, 'COM line not found'
    com = [float(x) for x in m.groups()]
    star = d / 'particles_subtracted.star'
    assert star.exists(), star
    return dict(dir=str(d), wall_s=wall, com_px=com, star=str(star))


def prep(out, n, com):
    d = out / f'prep-{n}'
    d.mkdir()
    ih = str(TOOLS / 'relion_image_handler')
    for name, src in (('ref', HEAD_MAP), ('mask', HEAD_MASK)):
        shifted = d / f'{name}_shifted288.mrc'
        run([ih, '--i', str(src), '--o', str(shifted), '--shift_x', str(-com[0]), '--shift_y', str(-com[1]),
             '--shift_z', str(-com[2])], d / f'{name}_shift.log', d, 600)
        if n == 288:
            shifted.rename(d / f'{name}.mrc')
        else:
            run([ih, '--i', str(shifted), '--o', str(d / f'{name}.mrc'), '--new_box', str(n)], d / f'{name}_box.log', d, 600)
            shifted.unlink()
    return dict(ref=str(d / 'ref.mrc'), mask=str(d / 'mask.mrc'))


def refine(out, label, n, sub, pr, seed='90', nmpi=3):
    d = out / f'ref-{label}'
    d.mkdir()
    pre = [str(REFINE.with_name('relion_refine'))] if nmpi == 1 else ['mpirun', '--allow-run-as-root', '-n', str(nmpi), str(REFINE)]
    argv = pre + ['--o', str(d / 'run'), '--i', sub['star'],
            '--ref', pr['ref'], '--solvent_mask', pr['mask']] + REFINE_FLAGS
    argv[argv.index('--random_seed') + 1] = seed
    save(d / 'argv.json', argv)
    print('START', label, time.strftime('%H:%M:%S'), flush=True)
    wall = run(argv, d / 'run.log', FIX, 4 * 3600)
    its = sorted(d.glob('run_it[0-9][0-9][0-9]_optimiser.star'))
    mt = [p.stat().st_mtime for p in its]
    per_it = [round(b - a, 1) for a, b in zip(mt, mt[1:])]
    res = float(read_star(str(d / 'run_model.star')).block('model_general').get('_rlnCurrentResolution', 'nan'))
    # postprocess with the windowed head mask (pinned I62 flags)
    pp = d / 'pp'
    pp.mkdir()
    run([str(TOOLS / 'relion_postprocess'), '--i', str(d / 'run_half1_class001_unfil.mrc'),
         '--i2', str(d / 'run_half2_class001_unfil.mrc'), '--o', str(pp / 'postprocess'), '--angpix', ANGPIX,
         '--mask', pr['mask'], '--force_mask', '--random_seed', '62006'], pp / 'run.log', d, 900)
    vals, _ = measure(str(d))
    print('DONE', label, round(wall, 1), 's', len(its), 'iterations', [round(v, 3) for v in vals[:3]], flush=True)
    return dict(dir=str(d), box=n, wall_s=wall, iterations=len(its) - 1, per_iteration_s=per_it,
                current_resolution=res, fsc143=vals[0], fsc50=vals[1], unmasked143=vals[2])


def euler_matrix(rot, tilt, psi):
    a, b, g = np.radians(rot), np.radians(tilt), np.radians(psi)
    ca, sa, cb, sb, cg, sg = np.cos(a), np.sin(a), np.cos(b), np.sin(b), np.cos(g), np.sin(g)
    cc, cs, sc, ss = cb * ca, cb * sa, sb * ca, sb * sa
    m = np.empty(a.shape + (3, 3))
    m[..., 0, 0] = cg * cc - sg * sa; m[..., 0, 1] = cg * cs + sg * ca; m[..., 0, 2] = -cg * sb
    m[..., 1, 0] = -sg * cc - cg * sa; m[..., 1, 1] = -sg * cs + cg * ca; m[..., 1, 2] = sg * sb
    m[..., 2, 0] = sc; m[..., 2, 1] = ss; m[..., 2, 2] = cb
    return m


def poses(run_dir):
    loop = read_star(str(Path(run_dir) / 'run_data.star')).block('particles').first_loop
    key = [f'{m}:{x:.2f}:{y:.2f}' for m, x, y in zip(loop['rlnMicrographName'], loop['rlnCoordinateX'], loop['rlnCoordinateY'])]
    ang = np.stack([np.asarray(loop[c], float) for c in ('rlnAngleRot', 'rlnAngleTilt', 'rlnAnglePsi')], 1)
    off = np.stack([np.asarray(loop[c], float) for c in ('rlnOriginXAngst', 'rlnOriginYAngst')], 1)
    return dict(zip(key, range(len(key)))), ang, off


def posecmp(a_dir, b_dir):
    ka, aa, oa = poses(a_dir)
    kb, ab, ob = poses(b_dir)
    common = [k for k in ka if k in kb]
    ia = np.array([ka[k] for k in common]); ib = np.array([kb[k] for k in common])
    ma = euler_matrix(*aa[ia].T); mb = euler_matrix(*ab[ib].T)
    tr = np.einsum('nij,nij->n', ma, mb)
    ang = np.degrees(np.arccos(np.clip((tr - 1) / 2, -1, 1)))
    doff = np.linalg.norm(oa[ia] - ob[ib], axis=1)
    q = lambda x: {p: round(float(np.percentile(x, p)), 3) for p in (50, 90, 99)}
    return dict(n=len(common), angle_deg=q(ang), angle_mean=round(float(ang.mean()), 3),
                frac_angle_gt_5deg=round(float((ang > 5).mean()), 4), offset_A=q(doff), offset_mean=round(float(doff.mean()), 3))


def cleanup(out):
    gone = 0
    for p in list(out.rglob('*')):
        if p.is_file() and (p.suffix == '.mrcs' or re.search(r'run_it\d{3}_(half\d_)?class\d{3}.*\.mrc$', p.name)
                            or re.search(r'run_(half\d_)?class\d{3}(_unfil)?\.mrc$', p.name) or p.name.startswith('postprocess') and p.suffix == '.mrc'):
            gone += p.stat().st_size; p.unlink()
    return gone


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('out', type=Path)
    ap.add_argument('--boxes', default='288,232,208')
    ap.add_argument('--order', default='288a,232,208,288b')
    ap.add_argument('--np', type=int, default=7)
    a = ap.parse_args()
    a.out = a.out.resolve()   # the tools run with cwd = the fixture; relative outputs would land inside it
    a.out.mkdir(exist_ok=False)
    boxes = [int(x) for x in a.boxes.split(',')]
    res = dict(inputs=dict(optimiser=str(NAT / 'run_optimiser.star'), head_mask=str(HEAD_MASK), head_map=str(HEAD_MAP),
                           refine=str(REFINE), tools=str(TOOLS), refine_flags=REFINE_FLAGS), sub={}, prep={}, refine={})
    for n in boxes:
        res['sub'][n] = subtract(a.out, n, a.np)
        print('SUBTRACTED', n, round(res['sub'][n]['wall_s'], 1), 's, COM', res['sub'][n]['com_px'], flush=True)
        res['prep'][n] = prep(a.out, n, res['sub'][n]['com_px'])
        save(a.out / 'summary.json', res)
    for label in a.order.split(','):
        n = int(re.match(r'\d+', label).group())
        res['refine'][label] = refine(a.out, label, n, res['sub'][n], res['prep'][n])
        save(a.out / 'summary.json', res)
    ref = res['refine'][a.order.split(',')[0]]['dir']
    res['posecmp_vs_first'] = {lab: posecmp(ref, r['dir']) for lab, r in res['refine'].items() if r['dir'] != ref}
    res['deleted_bytes'] = cleanup(a.out)
    save(a.out / 'summary.json', res)
    print(json.dumps({k: res[k] for k in ('posecmp_vs_first',)}, indent=1))
    print('I90_S0_DONE', a.out, flush=True)


if __name__ == '__main__':
    main()
