"""I44: one untimed, uninterrupted refinement from the frozen Q6 30k plan."""
import csv
import json
from pathlib import Path
import re
import shlex
import shutil
import subprocess as sp
import sys

R = Path(__file__).resolve().parent
T = R.parents[1]
S = T / 'src/wt/Q6-grid-diagnostics'
EXE = T / 'builds/Q6-grid-diagnostics/bin/relion_refine_mpi'
TRANSFER = T / 'runs/Q6-ctf-transfer'
BASE = T / 'runs/EMPIAR-10028/baseline-30k-r1'
DATA = T / 'datasets/EMPIAR-10028/30k'
OUTCOMES = ('hits', 'inserted', 'raced', 'key_cap', 'byte_cap', 'allocation', 'different_size')


def require(ok, msg):
    if not ok:
        raise RuntimeError(msg)


def write(path, text):
    with path.open('x') as f:
        f.write(text)


def stamp(path):
    s = path.stat()
    return s.st_dev, s.st_ino, s.st_size, s.st_mtime_ns, s.st_ctime_ns


def check_reports(folder, schedule, smoke=False):
    files = sorted(folder.glob('cache-grid-rank*.tsv'))
    require([p.name for p in files] == [f'cache-grid-rank{rank}.tsv' for rank in (1, 2)], 'Missing follower reports or unexpected leader report')
    require(not list(folder.glob('cache-rank*.txt')), 'Unexpected recompute reports')
    results = []
    for rank, file in enumerate(files, 1):
        lines = [line.split('\t') for line in file.read_text().splitlines() if not line.startswith('#')]
        require(lines[:2] == [['version', '1'], ['rank', str(rank)]] and lines[-1] == ['complete', '1'], f'{file}: missing header or completed-run footer')
        by_iteration = {}
        previous_keys = previous_bytes = 0
        for kind, iteration, *data in lines[2:-1]:
            it = int(iteration)
            state = by_iteration.setdefault(it, {'grids': {}, 'excluded': {}, 'overflow': None, 'total': None})
            require(state['total'] is None, f'{file}: data after iteration drain')
            if kind == 'excluded':
                scope, n = data
                require(scope not in state['excluded'] and int(n) > 0, f'{file}: invalid exclusion')
                state['excluded'][scope] = int(n)
                continue
            if kind == 'grid':
                grid = tuple(map(int, data[:7]))
                require(grid not in state['grids'] and len(state['grids']) < 32, f'{file}: invalid grid table')
                target, key, data = state['grids'], grid, data[7:]
            elif kind == 'grid_overflow':
                target, key = state, 'overflow'
                require(state[key] is None, f'{file}: duplicate overflow row')
            elif kind == 'iteration':
                keys, payload, calls = map(int, data[:3])
                require(previous_keys <= keys <= 1024 and previous_bytes <= payload <= 64 * 1024**2, f'{file}: retention not monotone or out of bounds')
                target, key, data = state, 'total', data[3:]
            else:
                raise RuntimeError(f'{file}: invalid row {kind}')
            eligible, *counts = map(int, data)
            require(len(counts) == len(OUTCOMES) and min(counts) >= 0 and sum(counts) == eligible, f'{file}: outcome counts do not balance')
            target[key] = counts
            if kind == 'iteration':
                rows = list(state['grids'].values()) + ([state['overflow']] if state['overflow'] else [])
                require([sum(col) for col in zip(*rows)] == counts or (not rows and not any(counts)), f'{file}: grid totals do not balance')
                require(calls == eligible + sum(state['excluded'].values()), f'{file}: excluded totals do not balance')
                require(keys - previous_keys == counts[OUTCOMES.index('inserted')], f'{file}: retained keys do not balance')
                state.update(keys=keys, bytes=payload)
                previous_keys, previous_bytes = keys, payload
        require(list(by_iteration) == schedule and all(x['total'] is not None for x in by_iteration.values()), f'{file}: report schedule mismatch')
        if smoke:
            require(by_iteration[1]['total'][0] > 0 and by_iteration[1]['total'][1] > 0,
                    f'{file}: smoke must exercise hits and inserts')
        else:
            require(all(sum(state['total']) + sum(state['excluded'].values()) > 0 for state in by_iteration.values()), f'{file}: empty iteration')
        results.append((rank, by_iteration))
    if smoke:
        require(sum(sum(its[1]['total']) for _, its in results) == 200, 'Smoke must exercise all 200 CTF calls')
    with (folder.parent / 'grid-summary.tsv').open('x', newline='') as f:
        out = csv.writer(f, delimiter='\t')
        out.writerow(('rank', 'iteration', 'full_x', 'full_y', 'grid_x', 'grid_y', 'grid_z', 'grid_n', 'optics_group',
                      'eligible', *OUTCOMES, 'retained_keys_all_grids', 'retained_bytes_all_grids'))
        for rank, iterations in results:
            for it, state in iterations.items():
                rows = list(state['grids'].items())
                if state['overflow']:
                    rows.append((('overflow', *([''] * 6)), state['overflow']))
                for grid, counts in sorted(rows, key=lambda row: tuple(str(x) for x in row[0])):
                    out.writerow((rank, it, *grid, sum(counts), *counts, state['keys'], state['bytes']))


def main():
    require(Path('/proc/self/fd/9').resolve() == T / 'gpu.lock', 'GPU lock is required')
    plan = json.loads((TRANSFER / 'plan.json').read_text())
    frozen = plan['arms']['on']
    argv = list(frozen['argv'])
    historic = shlex.split((BASE / 'command.sh').read_text())
    require(plan['cwd'] == str(DATA) and argv[:4] == historic[:4] == ['mpirun', '--allow-run-as-root', '-n', '3']
            and argv[5] == historic[5] == '--o' and argv[7:] == historic[7:], 'Frozen command drift')
    require(frozen['env'] == dict(plan['arms']['off']['env'], RELION_CTF_CACHE='1'), 'Frozen environment drift')
    require(not any(k.startswith('RELION_') and k != 'RELION_CTF_CACHE' for k in frozen['env']), 'Unexpected RELION mode')
    job = R / 'full-30k'
    env = dict(frozen['env'], TMPDIR=str(R / 'tmp'), CUDA_MPS_PIPE_DIRECTORY=str(R / 'no-mps'))
    require(not Path(env['CUDA_MPS_PIPE_DIRECTORY']).exists(), 'Private no-MPS path exists')
    require(not sp.check_output(['nvidia-smi', '--query-compute-apps=pid,process_name', '--format=csv,noheader'], env=env, text=True).strip(), 'GPU compute process (including MPS) present')
    require(shutil.which('mpirun', path=env['PATH']) == '/usr/bin/mpirun', 'Wrong MPI path')
    require('not found' not in sp.check_output(['ldd', EXE], env=env, text=True), 'Native binary dependencies missing')
    require(sp.check_output(['nvidia-smi', '--query-gpu=index,uuid,compute_cap', '--format=csv,noheader'], env=env, text=True).strip()
            == '0, GPU-33a20082-cda2-fcd5-243e-03421feb299b, 8.9', 'Pinned GPU changed')
    Path(env['TMPDIR']).mkdir()
    smoke = R / 'smoke-grid'
    (smoke / 'reports').mkdir(parents=True)
    smoke_env = dict(env, RELION_CTF_CACHE_GRID_STATS_DIR=str(smoke / 'reports'))
    write(R / 'stage.txt', 'native sm89 MPI smoke\n')
    sp.run(['bash', S / 'tests/run_ctf_cache_smoke.sh', EXE, smoke, '--ctf'], env=smoke_env, check=True)
    check_reports(smoke / 'reports', [1], smoke=True)
    write(R / 'smoke.pass', 'NATIVE_SM89_MPI_GRID_SMOKE_PASS\n')
    print('Native sm89 MPI grid smoke passed; preflighting frozen 30k inputs.', flush=True)
    require(shutil.disk_usage(R).free >= 24 * 1024**3, 'Need 24 GiB free for fresh 30k outputs')
    pins = (TRANSFER / 'input-executable-pins.sha256').read_text().splitlines()
    stack = DATA / 'subset.mrcs'
    stamp_before = stamp(stack)
    input_paths = {Path(line.split('  ', 1)[1]) for line in pins}
    for path in (stack, DATA / 'reference.mrc', DATA / 'subset-manifest.json', BASE / 'subset.star'):
        require(path in input_paths, f'Missing input pin: {path}')
    with (R / 'preflight.log').open('x') as log:
        print(f'disk_free_bytes {shutil.disk_usage(R).free}', file=log, flush=True)
        sp.run(['sha256sum', '-c', TRANSFER / 'input-executable-pins.sha256'], cwd=DATA, env=env, stdout=log, stderr=sp.STDOUT, check=True)
        sp.run(['sha256sum', '-c', R / 'executable.sha256'], env=env, stdout=log, stderr=sp.STDOUT, check=True)
    manifest = json.loads((DATA / 'subset-manifest.json').read_text())
    require((manifest['id'], manifest['images'], manifest['box']) == ('10028', 30000, 360)
            and stamp_before[2] == manifest['image_bytes'] + 1024 and stamp(stack) == stamp_before, 'Frozen stack geometry or identity changed')
    (job / 'reports').mkdir(parents=True)
    argv[4], argv[6] = str(EXE), str(job / 'run')
    env['RELION_CTF_CACHE_GRID_STATS_DIR'] = str(job / 'reports')
    write(job / 'plan.json', json.dumps({'argv': argv, 'env': env, 'cwd': str(DATA)}, indent=2) + '\n')
    print(f'Launching untimed 30k diagnostic: {shlex.join(argv)}', flush=True)
    with (job / 'refine.log').open('x') as log:
        run = sp.Popen(argv, cwd=DATA, env=env, stdout=log, stderr=sp.STDOUT)
        write(job / 'mpi.pid', f'{run.pid}\n')
        rc = run.wait()
        write(job / 'mpi.exit', f'{rc}\n')
    require(rc == 0, f'MPI exited {rc}')
    require(stamp(stack) == stamp_before, 'Particle stack changed during diagnostic')
    sp.run(['sha256sum', '-c', R / 'executable.sha256'], env=env, check=True)
    log = (job / 'refine.log').read_text()
    for marker in ('CUDA-ACC=single', 'Number of MPI processes                 = 3',
                   'Number of threads per MPI process       = 4', 'Auto-refine: Refinement has converged, stopping now...'):
        require(marker in log, f'Missing log marker: {marker}')
    for rank in (1, 2):
        for thread in range(4):
            require(f'Thread {thread} on follower {rank} mapped to device 0' in log, 'Unexpected CUDA mapping')
        require((job / f'run_half{rank}_class001_unfil.mrc').stat().st_size > 0, 'Missing final half-map')
    schedule = list(map(int, re.findall(r'Expectation iteration\s+(\d+)', log)))
    require(len(schedule) >= 4 and schedule == list(range(1, len(schedule) + 1)), 'Incomplete or nonconsecutive expectation schedule')
    check_reports(job / 'reports', schedule)
    write(R / 'diagnostic.pass', 'UNTIMED_DIAGNOSTIC_PASS\n')
    print('Untimed full diagnostic passed; see full-30k/grid-summary.tsv.', flush=True)


if __name__ == '__main__':
    main()
