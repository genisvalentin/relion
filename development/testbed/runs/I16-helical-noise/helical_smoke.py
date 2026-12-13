"""Exercise production helical masking in CUDA 2D classification, not scientific validation."""
import os
import shlex
import subprocess
import sys
from pathlib import Path

T = Path(__file__).resolve().parents[2]
R = Path(__file__).resolve().parent
P = Path('/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults')
S = T / 'fixtures/sub200.star'
B = T / 'builds/I16-helical-noise/bin/relion_refine'
sys.path[:0] = [str(T / 'tools'), str(T / 'runs/A1/pydeps')]
from starfile_np import read_star


def main():
    rows = read_star(S).block('particles').first_loop
    names = rows['rlnImageName']
    if len(names) != 200 or len(set(names)) != 200:
        raise ValueError('unexpected fixture identities/count')
    paths = {row.split('@', 1)[1] for row in names}
    if not all((P / path).is_file() for path in paths):
        raise ValueError('fixture stack missing')
    for col in ('rlnAnglePsi', 'rlnAngleTilt'):
        if not all(float('-inf') < float(x) < float('inf') for x in rows[col]):
            raise ValueError(f'nonfinite {col}')
    dry = sys.argv[1:] == ['--preflight']
    reuse = sys.argv[1:] == ['--reuse-helical-noise']
    if not dry and not reuse and sys.argv[1:]:
        raise ValueError('unexpected arguments')
    if not dry:
        build_log = (R / 'native-build.log').read_text()
        if 'BUILD_EXIT=0' not in build_log or not B.is_file():
            raise RuntimeError('I16 native build has not passed')
        import hashlib
        with B.open('rb') as stream:
            digest = hashlib.file_digest(stream, 'sha256').hexdigest()
        if f'{digest}  {B}' not in build_log:
            raise RuntimeError('binary mismatch')
    env = os.environ.copy()
    env.update(CUDA_MPS_PIPE_DIRECTORY=str(R / 'no-mps'),
               LD_LIBRARY_PATH='/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH', ''))
    env.pop('GPU_LOCK_ALLOW_BUSY', None)
    for mode, diameter, zero in [('helical-noise', 100, 0), ('helical-zero', 100, 1), ('nonhelical-noise', -1, 0)]:
        out = R / 'smoke' / mode
        cmd = [str(B), '--i', str(S), '--o', str(out / 'run'), '--K', '1', '--iter', '1',
               '--ctf', '--norm', '--scale', '--particle_diameter', '200', '--psi_step', '15',
               '--oversampling', '1', '--offset_range', '2', '--offset_step', '2',
               '--gpu', '0', '--j', '4', '--pool', '10', '--random_seed', '1', '--pad', '1']
        if diameter > 0:
            cmd += ['--helical_outer_diameter', str(diameter)]
        if zero:
            cmd += ['--zero_mask']
        print(mode, shlex.join(cmd), flush=True)
        if dry:
            continue
        if not (reuse and mode == 'helical-noise'):
            out.mkdir(parents=True, exist_ok=False)
            with (out / 'refine.log').open('x') as log:
                log.write(shlex.join(cmd) + '\n'); log.flush()
                wrap = ['flock', '/tmp/relion-opt-build-or-bench.lock', str(T / 'gpu_lock.sh')]
                subprocess.run(wrap + cmd, cwd=P, env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
        text = (out / 'refine.log').read_text(errors='replace')
        if text.splitlines()[0] != shlex.join(cmd):
            raise RuntimeError(f'{mode}: command mismatch')
        if 'Thread 0 mapped to device 0' not in text or 'Expectation iteration 1 of 1' not in text:
            raise RuntimeError(f'{mode}: missing accelerated expectation evidence')
        model = read_star(out / 'run_it001_model.star').block('model_general')
        opt = read_star(out / 'run_it001_optimiser.star').block('optimiser_general')
        data = read_star(out / 'run_it001_data.star').block('particles').first_loop
        if (int(model.get('_rlnReferenceDimensionality')) != 2 or int(model.get('_rlnDataDimensionality')) != 2
                or float(opt.get('_rlnHelicalMaskTubeOuterDiameter')) != diameter
                or int(opt.get('_rlnDoZeroMask')) != zero or set(data['rlnImageName']) != set(names)
                or (out / 'run_it001_classes.mrcs').stat().st_size <= 1024):
            raise RuntimeError(f'{mode}: outputs do not confirm intended branch conditions')
        print(mode, 'VERIFIED', flush=True)
    print(f'{"PREFLIGHT" if dry else "SMOKE"}_OK {len(names)} images across {len(paths)} stacks', flush=True)


if __name__ == '__main__':
    main()
