#!/usr/bin/env python3
"""Build FIX-RIB-MB6K v3: the user's new body masks (2026-12-09, *_mask_hermes.mrc) on the v2 consensus restart.

usage: rebuild288_v3.py            (launch from the testbed root under the bench lock and gpu_lock.sh)

Why: the user found the SSU head problematic with the v1/v2 masks and supplied a new mask set for future jobs
(intake: runs/I62/mask-intake-r2, intake_masks_r2.py). Completed benchmarks are NOT re-run on v3.

- fixture-288-r2: the r2 masks resampled 360 -> 288 with prepare288.mask_copy (same trilinear routine and frame as r1),
  bodies.star with the r1 rows (relative-to 2/1/2, sigma 10 deg / 2.7 A); particles.star, particles.mrcs and
  reference.mrc are symlinks to fixture-288-r1 (unchanged inputs).
- The consensus does not read body masks, so the v2 consensus restart (baseline-288-r2/restart.sha256) is reused.
- native-a: the v2 native argv with only --o and --multibody_masks changed (same binary builds/V11-Ada).
- Per-body scoring with the v3 masks. Afterwards every per-iteration map is deleted except the replay checkpoints:
  the iteration before the joined pass and the iteration before each change of the fixed-body set (read from the log,
  because the v3 trajectory need not match v2), plus the final maps (gate control).
Numbers on v3 are comparable only with other v3 runs.
"""
import json, re, shutil, subprocess, sys
from pathlib import Path

sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I62')
import baseline as b  # noqa: E402
import prepare288 as p288  # noqa: E402
from rebuild288_v2 import checkpoint_files, structure  # noqa: E402

ROOT = b.T / 'runs/I62'
FIX1 = ROOT / 'fixture-288-r1'
INTAKE = ROOT / 'mask-intake-r2'
FIX = ROOT / 'fixture-288-r2'
V2 = ROOT / 'baseline-288-r2'
OUT = ROOT / 'baseline-288-r3'
NAMES = ('mask_lsu.mrc', 'mask_ssu_body.mrc', 'mask_ssu_head.mrc')
ROWS = ('2', '1', '2')


def make_fixture():
    subprocess.run(['sha256sum', '-c', '--quiet', 'inputs.sha256'], cwd=FIX1, check=True)
    subprocess.run(['sha256sum', '-c', '--quiet', 'inputs.sha256'], cwd=INTAKE, check=True)
    FIX.mkdir(exist_ok=False)
    for name in ('particles.star', 'particles.mrcs', 'reference.mrc'):
        (FIX / name).symlink_to(FIX1 / name)
    stats = {name: p288.mask_copy(INTAKE / name, FIX / name) for name in NAMES}
    (FIX / 'bodies.star').write_text('data_\n\nloop_\n_rlnBodyMaskName #1\n_rlnBodyRotateRelativeTo #2\n'
                                     '_rlnBodySigmaAngles #3\n_rlnBodySigmaOffsetAngst #4\n' +
                                     ''.join(f'{FIX / n} {r} 10 2.7\n' for n, r in zip(NAMES, ROWS)))
    old = (FIX1 / 'bodies.star').read_text().replace(str(FIX1), str(FIX))
    assert old == (FIX / 'bodies.star').read_text(), 'bodies.star rows differ from r1'
    pin = (*NAMES, 'bodies.star')
    (FIX / 'inputs.sha256').write_text(''.join(f'{b.h(FIX / k)}  {k}\n' for k in pin) +
                                       ''.join(f'{b.h(FIX1 / k)}  {FIX1 / k}\n' for k in ('particles.star', 'particles.mrcs', 'reference.mrc')))
    receipt = dict(version='FIX-RIB-MB6K v3', masks_source=str(INTAKE), masks_intake=json.loads((INTAKE / 'intake.json').read_text())['versus_r1'],
                   resample='prepare288.mask_copy 360 -> 288 (trilinear, same frame as fixture-288-r1)', mask_stats=stats,
                   particles_reference=str(FIX1))
    (FIX / 'fixture.json').write_text(json.dumps(receipt, indent=2, default=str) + '\n')
    (FIX / 'KEEP').write_text('FIX-RIB-MB6K v3 inputs (user mask set 2026-12-09)\n')
    print('FIXTURE_V3', FIX, flush=True)


def main():
    assert shutil.disk_usage(b.T).free > 60e9, 'less than 60 GB free on the testbed disk'
    b.preflight()
    make_fixture()
    subprocess.run(['sha256sum', '-c', '--quiet', 'inputs.sha256'], cwd=FIX, check=True)
    subprocess.run(['sha256sum', '-c', '--quiet', str(V2 / 'restart.sha256')], check=True)
    expected = b.roster(FIX / 'particles.star')
    OUT.mkdir(exist_ok=False)
    (OUT / 'particles.star').symlink_to(FIX / 'particles.star')
    shutil.copyfile(V2 / 'restart.sha256', OUT / 'restart.sha256')
    env = {k: v for k, v in b.os.environ.items() if not k.startswith('RELION_')}
    env['LD_LIBRARY_PATH'] = '/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH', '')
    env = b.launch_env(env)
    deps = {'workdir': FIX, 'monitor_stack': FIX1 / 'particles.mrcs'}

    n2 = json.loads((V2 / 'native-a/argv.json').read_text())
    assert n2[:7] == ['mpirun', '--allow-run-as-root', '-n', '3', str(b.B / 'bin/relion_refine_mpi'), '--o', str(V2 / 'native-a/run')]
    args = n2[7:]
    assert args[:2] == ['--continue', str(V2 / 'consensus/run_it002_optimiser.star')]
    i = args.index('--multibody_masks')
    assert args[i + 1] == str(FIX1 / 'bodies.star')
    args[i + 1] = str(FIX / 'bodies.star')
    log = b.run(OUT / 'native-a', args, env, 5400, **deps)
    b.score(OUT / 'native-a', env, expected, log, box=288, angpix='1.675', masks=FIX, workdir=FIX)

    s2 = structure((V2 / 'native-a/run.log').read_text(errors='replace'))
    s3 = structure(log)
    b.save(OUT / 'structure.json', dict(v2=s2, v3=s3, identical=s2 == s3))
    print('STRUCTURE identical to v2' if s2 == s3 else f'STRUCTURE v3={s3} (v2={s2})', flush=True)

    # replay checkpoints: the iteration before each change of the fixed-body set and before the last (joined) pass
    its, _ = s3
    ck = set()
    for (i0, f0), (i1, f1) in zip(its, its[1:]):
        if f1 != f0:
            ck.add(i1 - 1)
    if its:
        ck.add(its[-1][0] - 1)
    keep = set(Path(l.split(None, 1)[1].strip()) for l in (OUT / 'restart.sha256').read_text().splitlines())
    for it in sorted(ck):
        opt = OUT / f'native-a/run_it{it:03d}_optimiser.star'
        if opt.is_file():
            keep.update(checkpoint_files(opt))
    (OUT / 'checkpoints.sha256').write_text(''.join(f'{b.h(p)}  {p}\n' for p in sorted(keep)))
    b.save(OUT / 'checkpoints.json', dict(iterations=sorted(ck)))
    n = nb = 0
    d = OUT / 'native-a'
    for p in d.rglob('*'):
        if p.is_file() and not p.is_symlink() and p not in keep and (
                (p.name.startswith('run_it') and p.suffix == '.mrc') or p.suffix == '.bild'):
            nb += p.stat().st_size; n += 1; p.unlink()
    shutil.rmtree(d / 'tmp', ignore_errors=True)
    print(f'CLEANUP {n} files {nb / 1e9:.1f} GB; kept {len(keep)} checkpoint files; checkpoints {sorted(ck)}', flush=True)
    (OUT / 'KEEP').write_text('FIX-RIB-MB6K v3 native-a control and replay checkpoints (see checkpoints.json); '
                              'restart = baseline-288-r2 consensus\n')
    print('I62_V3_REBUILD_COMPLETE', OUT, flush=True)


if __name__ == '__main__':
    main()
