"""One frozen EMPIAR-10028 30k same-binary screen; use run.sh."""
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess as sp
import sys
import time

OUT = Path(__file__).resolve().parent
ROOT = OUT.parents[1]
BASE = ROOT / 'runs/EMPIAR-10028/baseline-30k-r1'
DATA = ROOT / 'datasets/EMPIAR-10028/30k'
EXE = ROOT / 'builds/Q6-ctf-cache/bin/relion_refine_mpi'
QUAL = ROOT / 'runs/Q6-ctf-cache/qualification.kO3T42'
POST = Path('/opt/relion-opt-tools/relion-fixed/bin/relion_postprocess')
CUBINS = '/opt/cuda/current/bin/cuobjdump'
STACK = DATA / 'subset.mrcs'
GPU = 'GPU-33a20082-cda2-fcd5-243e-03421feb299b'
ENV = dict(PATH='/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
           HOME=str(Path.home()), LC_ALL='C', LD_LIBRARY_PATH='/opt/cuda/current/lib64',
           TMPDIR=str(OUT / 'tmp'), CUDA_MPS_PIPE_DIRECTORY=str(OUT / 'no-mps'),
           PYTHONPATH=str(ROOT / 'runs/A1/pydeps'))
PINS = {
    EXE: 'efbd666a7e17da20866ced9fac31b0f4c640b32988e6a2be30e4b47a18468703',
    DATA / 'reference.mrc': 'ff14c378be390c023999a5b542065f48984efa2eacb8397c0582b6eb8b8f9a4b',
    DATA / 'mask.mrc': '813b7fcf42117487ca3ff2537c3ae42bbc3f4a94a1765d425c29d8c84c257a50',
    BASE / 'subset.star': '676206240ff011017a5f663a28d55a2331711cbaa568be6e3cd5f2de7008e2e9',
    BASE / 'command.sh': '8f9fcf7843e19ad4853db58644e75c64bedfac42164e6705ca2474259dbc3560',
    BASE / 'pp/postprocess.star': '22fb190b376ed9f32e4ce8050cea21de47ba7795be5cf1526a70a6e8fd8b480e',
    DATA / 'subset-manifest.json': '7095cd995481c0298d48a0acc8db68a5a22153916bc458e10fc8057c5103272a',
    POST: 'd7dfa758df2a082ac4ef6012dcbcc9e862af8e742a839a94aa500ba123c6948c',
    Path('/usr/bin/mpirun'): '96ab74bcbe60c8b6a750cd3b726ce6b2360991bcbc2a16635525a1979fc252ff',
    ROOT / 'tools/fsc_metrics.py': '4c55bdb0de4c66f3f78ad9b93001b259e7b40effd44cd6e655a76cc0ec8916be',
    ROOT / 'tools/starfile_np.py': 'dcaef6f2beee4ff78b250325ea0f68427a6f55c7d4d764e10ae492a37a6a92ca',
    ROOT / 'gpu_lock.sh': 'b3f6e3ea6c64903179419d1db4ae47667b4334a0050977ddaeb11326f7957303',
}


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def capture(*args):
    return sp.check_output(args, cwd=DATA, env=ENV, text=True).strip()


def write(path, text):
    with path.open('x') as f:
        f.write(text)


def verify(path, expected):
    with path.open('rb') as f:
        digest = hashlib.file_digest(f, 'sha256').hexdigest()
    require(digest == expected, f'SHA-256 mismatch: {path}: {digest}')
    return f'{digest}  {path}'


def stamp(path):
    s = path.stat()
    return s.st_dev, s.st_ino, s.st_size, s.st_mtime_ns, s.st_ctime_ns


def idle_gpu():
    require(not Path(ENV['CUDA_MPS_PIPE_DIRECTORY']).exists(), 'Private no-MPS path unexpectedly exists')
    require(not capture('nvidia-smi', '--query-compute-apps=pid,process_name', '--format=csv,noheader'),
            'GPU compute process present (including any MPS server)')
    require(not re.search(r'nvidia-cuda-mps', capture('ps', '-eo', 'args')),
            'MPS control or server process visible')


def plans():
    historical = shlex.split((BASE / 'command.sh').read_text())
    require(historical[:5] == ['mpirun', '--allow-run-as-root', '-n', '3',
                             str(ROOT / 'builds/S2-adaptive/bin/relion_refine_mpi')], 'Historical MPI command changed')
    require(shutil.which('mpirun', path=ENV['PATH']) == '/usr/bin/mpirun', 'Unexpected MPI launcher')
    require(historical[5:7] == ['--o', str(BASE / 'run')], 'Historical output changed')
    pp_header = (BASE / 'pp/postprocess.star').read_text().splitlines()[1]
    require(pp_header.startswith('# '), 'Historical postprocess command missing')
    post = shlex.split(pp_header[2:])
    require(post == ['--mask', str(DATA / 'mask.mrc'), '--i', str(BASE / 'run_half1_class001_unfil.mrc'),
                     '--o', str(BASE / 'pp/postprocess'), '--angpix', '1.34', '--auto_bfac', '--autob_lowres', '10'],
            'Historical postprocess recipe changed')
    result = {}
    for mode in ('off', 'on'):
        folder = OUT / mode
        argv = historical.copy()
        argv[4] = str(EXE)
        argv[6] = str(folder / 'run')
        env = ENV.copy()
        if mode == 'on':
            env['RELION_CTF_CACHE'] = '1'
        pp = [str(POST), *post]
        pp[4], pp[6] = str(folder / 'run_half1_class001_unfil.mrc'), str(folder / 'pp/postprocess')
        result[mode] = {'argv': argv, 'env': env, 'postprocess': pp}
    off, on = result['off'], result['on']
    require([i for i, (x, y) in enumerate(zip(off['argv'], on['argv'])) if x != y] == [6], 'Pair argv mismatch')
    require(on['env'] == off['env'] | {'RELION_CTF_CACHE': '1'}, 'Pair environment mismatch')
    return result


def preflight(locked):
    require(not any((OUT / p).exists() for p in ('off', 'on', 'tmp', 'pair PASS', 'exit-code.txt')),
            'Run outputs already exist; refusing reuse')
    digests = [verify(p, h) for p, h in PINS.items()]
    require(digests[0] in (QUAL / 'executables.sha256').read_text().splitlines(), 'MPI binary not in qualification pin')
    revision = capture('git', '-C', str(ROOT / 'src/wt/Q6-ctf-cache'), 'rev-parse', 'HEAD')
    require(revision.startswith('390fb6c6'), 'Q6 branch HEAD mismatch')
    require('EXIT_CODE 0' in (BASE / 'refine.log').read_text().splitlines(), 'Historical refinement failed')
    manifest = json.loads((DATA / 'subset-manifest.json').read_text())
    require((manifest['id'], manifest['images'], manifest['box']) == ('10028', 30000, 360), 'Fixture geometry mismatch')
    before = stamp(STACK)
    require(before[2] == manifest['image_bytes'] + 1024, 'Particle stack size mismatch')
    digests.append(verify(STACK, manifest['stack_sha256']))
    require(stamp(STACK) == before, 'Particle stack changed while hashing')
    cubins = capture(CUBINS, '--list-elf', str(EXE))
    require('sm_89.cubin' in cubins, 'Native sm_89 cubin missing')
    require(capture('nvidia-smi', '--query-gpu=index,uuid,compute_cap', '--format=csv,noheader') == f'0, {GPU}, 8.9',
            'Pinned GPU changed')
    if locked:
        idle_gpu()
    require(shutil.disk_usage(OUT).free >= 32 * 1024**3, 'Need 32 GiB free for fresh arm outputs')
    require('not found' not in capture('ldd', str(EXE)) + capture('ldd', str(POST)), 'Executable dependency missing')
    baseline = capture(sys.executable, str(ROOT / 'tools/fsc_metrics.py'), str(BASE))
    require(baseline == (BASE / 'fsc.txt').read_text().strip(), 'Historical FSC metric mismatch')
    plan = plans()
    print(f'Q6 worktree: {revision}; qualification build source record: {(QUAL / "source-revision.txt").read_text().strip()}')
    print(capture('mpirun', '--version'), cubins, *digests, baseline, sep='\n')
    print('Preflight passed: two commands differ only by --o; sole environment delta RELION_CTF_CACHE=1; all diagnostic/trace env absent.', flush=True)
    return plan, before, digests


def run_arm(folder, plan):
    idle_gpu()
    verify(EXE, PINS[EXE])
    print(f'Launching {folder.name}: {shlex.join(plan["argv"])}', flush=True)
    with (folder / 'refine.log').open('x', buffering=1) as log, (folder / 'gpu.csv').open('x') as gpu:
        print('HOST_LOADAVG ' + Path('/proc/loadavg').read_text().strip(), file=log)
        print('\n'.join(capture('ps', '-eo', 'pid,pcpu,comm', '--sort=-pcpu').splitlines()[:8]), file=log)
        monitor = sp.Popen(['nvidia-smi', f'--id={GPU}',
                            '--query-gpu=timestamp,temperature.gpu,clocks.sm,power.draw,utilization.gpu,memory.used',
                            '--format=csv', '-l', '10'], cwd=DATA, env=ENV, stdout=gpu, stderr=sp.STDOUT)
        try:
            start = time.monotonic()
            rc = sp.call(plan['argv'], cwd=DATA, env=plan['env'], stdout=log, stderr=sp.STDOUT)
            wall = time.monotonic() - start
            print(f'WALL_SECONDS {wall:.3f}\nEXIT_CODE {rc}', file=log)
        finally:
            monitor.terminate()
            monitor.wait(timeout=15)
    require(rc == 0, f'{folder.name} MPI exit {rc}')
    s = (folder / 'refine.log').read_text()
    for marker in ('CUDA-ACC=single', 'Number of MPI processes                 = 3',
                   'Number of threads per MPI process       = 4', 'is split between 2 followers',
                   'Auto-refine: Refinement has converged, stopping now...'):
        require(marker in s, f'{folder.name} missing log marker: {marker}')
    for rank in (1, 2):
        for thread in range(4):
            require(f'Thread {thread} on follower {rank} mapped to device 0' in s, 'Unexpected CUDA mapping')
    require('Post-CC global iteration 2:' not in s, 'Unexpected schedule heuristic')
    for h in (1, 2):
        name = f'run_half{h}_class001_unfil.mrc'
        require((folder / name).stat().st_size == (BASE / name).stat().st_size, f'{folder.name} wrong half-map size')
    require((folder / 'run_data.star').stat().st_size > 0, 'Final particle STAR missing')
    angles = [float(x) for x in re.findall(r'OrientationalSampling=\s*([0-9.]+)', s)]
    iterations = re.findall(r'Expectation iteration\s+(\d+)', s)
    require(angles and iterations, 'Missing refinement schedule markers')
    write(folder / 'schedule.json', json.dumps({'expectation_iterations': iterations, 'finest_degrees': min(angles)}, indent=2) + '\n')
    print(f'{folder.name} MPI completed: {wall:.3f} s', flush=True)
    return wall


def gate(filename, *runs):
    with (OUT / filename).open('x') as f:
        rc = sp.call([sys.executable, str(ROOT / 'tools/fsc_metrics.py'), '--gate', *map(str, runs)],
                     cwd=DATA, env=ENV, stdout=f, stderr=sp.STDOUT)
    print((OUT / filename).read_text(), end='', flush=True)
    return rc


def main():
    require(sys.argv[1:] in (['--preflight'], ['--locked']), 'Use run.sh [--preflight]')
    locked = sys.argv[1] == '--locked'
    if locked:
        require(Path('/proc/self/fd/9').resolve() == ROOT / 'gpu.lock', 'GPU-lock wrapper required')
    plan, stack_stamp, digests = preflight(locked)
    if not locked:
        return 0
    write(OUT / 'input-executable-pins.sha256', '\n'.join(digests) + '\n')
    write(OUT / 'plan.json', json.dumps({'cwd': str(DATA), 'arms': plan}, indent=2, sort_keys=True) + '\n')
    write(OUT / 'scope.txt', 'One fixed-order off/on transfer screen, not replicated. Host and order effects are uncontrolled; no repeatable speedup, cache hit-rate/engagement evidence, schedule optimization, or default promotion is claimed. Historical S2 fixture is a separate scientific check only, never a timing comparator. Missing Ghostscript (if reported) affects the PDF only.\n')
    Path(ENV['TMPDIR']).mkdir()
    for mode, spec in plan.items():
        folder = OUT / mode
        folder.mkdir()
        (folder / 'pp').mkdir()
        write(folder / 'command.sh', shlex.join(spec['argv']) + '\n')
        write(folder / 'postprocess-command.sh', shlex.join(spec['postprocess']) + '\n')
    wall = {mode: run_arm(OUT / mode, spec) for mode, spec in plan.items()}
    write(OUT / 'paired-timing.json', json.dumps({'off_seconds': wall['off'], 'on_seconds': wall['on'],
                                                'on_minus_off_percent': 100 * (wall['on'] / wall['off'] - 1),
                                                'single_pair': True}, indent=2) + '\n')
    for path, digest in PINS.items():
        verify(path, digest)
    require(stamp(STACK) == stack_stamp, 'Particle stack changed during the pair')
    for mode, spec in plan.items():
        folder = OUT / mode
        with (folder / 'postproc.log').open('x') as log:
            sp.run(spec['postprocess'], cwd=DATA, env=ENV, check=True, stdout=log, stderr=sp.STDOUT)
        require((folder / 'pp/postprocess.star').stat().st_size > 0, 'Missing postprocess STAR')
    verify(POST, PINS[POST])
    verify(DATA / 'mask.mrc', PINS[DATA / 'mask.mrc'])
    pair = gate('same-binary-fsc.txt', OUT / 'off', OUT / 'on')
    history = gate('historical-fsc.txt', BASE, OUT / 'off', OUT / 'on')
    write(OUT / 'quality-status.json', json.dumps({'same_binary_gate_exit': pair, 'historical_fixture_gate_exit': history,
                                                'promotion': False}, indent=2) + '\n')
    return int(bool(pair or history))


if __name__ == '__main__':
    raise SystemExit(main())
