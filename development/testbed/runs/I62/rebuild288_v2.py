#!/usr/bin/env python3
"""Rebuild the FIX-RIB-MB6K restart and replay checkpoints as v2 (runs/I62/baseline-288-r2).

usage: rebuild288_v2.py            (launch from the testbed root under the bench lock and gpu_lock.sh)

Why: the v1 restart half maps (baseline-288-r1/consensus/run_it002_half{1,2}_class001.mrc) and the native-a replay
checkpoint maps (it006/it011/it013) were deleted on 2026-12-09 to recover disk space. GPU refinements are not bitwise
reproducible, so v2 is a NEW restart: numbers on v2 are comparable only with other v2 runs.

Same fixture (fixture-288-r1, inputs.sha256), same binary (builds/V11-Ada, 5897ed9d), and the v1 argv byte for byte
except the output/continue paths: consensus (2 iterations) -> restart.sha256 -> native-a (45-update cap, native
convergence) -> I62 per-body scoring. Afterwards every per-iteration map is deleted except the replay checkpoints
(every file a --continue from run_it006/011/013 reads) and the final half maps (gate control). PTX JIT stays enabled.
"""
import json, re, shutil, subprocess, sys
from pathlib import Path

sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I62')
import baseline as b  # noqa: E402

ROOT = b.T / 'runs/I62'
FIX = ROOT / 'fixture-288-r1'
V1 = ROOT / 'baseline-288-r1'
OUT = ROOT / 'baseline-288-r2'
CKPT_ITERS = (6, 11, 13)          # census points U7, U12, J14 continue from these (U1 from the consensus restart)
OPT_FIELDS = ('_rlnModelStarFile', '_rlnModelStarFile2', '_rlnExperimentalDataStarFile', '_rlnOrientSamplingStarFile')


def checkpoint_files(opt):
    files = [opt]
    for line in opt.read_text().splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[0] in OPT_FIELDS:
            files.append(Path(parts[1]))
    for m in [f for f in files if f.name.endswith('_model.star')]:
        files += [Path(t) for t in m.read_text().split() if t.endswith('.mrc') and t.startswith('/')]
    for f in files:
        assert f.is_file(), f
    return files


def structure(log):
    """[(expectation iteration, sorted fixed bodies announced just before it)], plus the joined-pass iteration."""
    out, fixed = [], set()
    for line in log.splitlines():
        m = re.match(r'\s*Body: (\d+) with rotational accuracy of [0-9.]+ will be kept fixed', line)
        if m:
            fixed.add(int(m.group(1)))
        m = re.match(r'\s*Expectation iteration\s+(\d+)', line)
        if m:
            out.append((int(m.group(1)), sorted(fixed)))
            fixed = set()
    joined = re.search(r'entering last iteration where two halves will be combined', log) is not None
    return out, joined


def main():
    assert shutil.disk_usage(b.T).free > 60e9, 'less than 60 GB free on the testbed disk'
    b.preflight()
    subprocess.run(['sha256sum', '-c', '--quiet', 'inputs.sha256'], cwd=FIX, check=True)
    expected = b.roster(FIX / 'particles.star')
    OUT.mkdir(exist_ok=False)
    (OUT / 'particles.star').symlink_to(FIX / 'particles.star')
    env = {k: v for k, v in b.os.environ.items() if not k.startswith('RELION_')}
    env['LD_LIBRARY_PATH'] = '/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH', '')
    env = b.launch_env(env)
    deps = {'workdir': FIX, 'monitor_stack': FIX / 'particles.mrcs'}

    # consensus: v1 argv with only --o changed
    a1 = json.loads((V1 / 'consensus/argv.json').read_text())
    assert a1[:7] == ['mpirun', '--allow-run-as-root', '-n', '3', str(b.B / 'bin/relion_refine_mpi'), '--o', str(V1 / 'consensus/run')]
    b.run(OUT / 'consensus', a1[7:], env, 1800, **deps)
    restart = b.check_checkpoint(OUT / 'consensus', b.CONSENSUS_MAX, expected, box=288)
    (OUT / 'restart.sha256').write_text(''.join(f'{b.h(p)}  {p}\n' for p in restart))

    # native-a: v1 argv with only --o and --continue changed
    n1 = json.loads((V1 / 'native-a/argv.json').read_text())
    assert n1[:7] == ['mpirun', '--allow-run-as-root', '-n', '3', str(b.B / 'bin/relion_refine_mpi'), '--o', str(V1 / 'native-a/run')]
    args = n1[7:]
    assert args[:2] == ['--continue', str(V1 / 'consensus/run_it002_optimiser.star')]
    args[1] = str(OUT / 'consensus/run_it002_optimiser.star')
    subprocess.run(['sha256sum', '-c', '--quiet', str(OUT / 'restart.sha256')], check=True)
    log = b.run(OUT / 'native-a', args, env, 5400, **deps)
    b.score(OUT / 'native-a', env, expected, log, box=288, angpix='1.675', masks=FIX, workdir=FIX)

    # trajectory structure vs v1 (census point semantics)
    s1 = structure((V1 / 'native-a/run.log').read_text(errors='replace'))
    s2 = structure(log)
    b.save(OUT / 'structure.json', dict(v1=s1, v2=s2, identical=s1 == s2))
    print('STRUCTURE identical' if s1 == s2 else f'STRUCTURE differs v1={s1} v2={s2}', flush=True)

    # keep the replay checkpoints + final maps, delete every other per-iteration map, angdist .bild and tmp/
    keep = set(restart)
    for it in CKPT_ITERS:
        opt = OUT / f'native-a/run_it{it:03d}_optimiser.star'
        if opt.is_file():
            keep.update(checkpoint_files(opt))
    (OUT / 'checkpoints.sha256').write_text(''.join(f'{b.h(p)}  {p}\n' for p in sorted(keep)))
    n = nb = 0
    for d in (OUT / 'consensus', OUT / 'native-a'):
        for p in d.rglob('*'):
            if p.is_file() and not p.is_symlink() and p not in keep and (
                    (p.name.startswith('run_it') and p.suffix == '.mrc') or p.suffix == '.bild'):
                nb += p.stat().st_size; n += 1; p.unlink()
        shutil.rmtree(d / 'tmp', ignore_errors=True)
    print(f'CLEANUP {n} files {nb / 1e9:.1f} GB; kept {len(keep)} checkpoint files', flush=True)
    (OUT / 'KEEP').write_text('FIX-RIB-MB6K v2 restart, native-a v2 control and replay checkpoints (it006/011/013)\n')
    print('I62_V2_REBUILD_COMPLETE', OUT, flush=True)


if __name__ == '__main__':
    main()
