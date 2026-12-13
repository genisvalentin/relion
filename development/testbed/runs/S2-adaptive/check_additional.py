"""Run under the build/bench flock and gpu_lock.sh from the testbed root."""
import os
from pathlib import Path
import shlex
import subprocess
import sys

root = Path(__file__).resolve().parents[2]
runs = root / 'runs/S2-adaptive'
legacy = root / 'runs/L3/baseline_pad1/run_it001_optimiser.star'
project = Path('/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults')
checker = root / 'src/wt/S2-adaptive/tests/check_post_cc_maxsig.py'
fresh = shlex.split(next(line[2:] for line in legacy.read_text().splitlines() if line.startswith('# --o ')))
if '_rlnDoPostCcMaxSig' in legacy.read_text() or '--maxsig' in fresh:
    raise RuntimeError('expected a pre-feature checkpoint and unmodified baseline arguments')
resume = ['--continue', str(legacy), '--o', 'PLACEHOLDER', '--preread_images',
          '--dont_combine_weights_via_disc', '--pool', '30', '--j', '4', '--gpu', '0']
for name, build, base, extra, verify in (
    ('legacy_default', 'S2-adaptive', resume, [], ['off']),
    ('legacy_parent', 'INT2-bench', resume, [], ['off']),
    ('fresh_override_minus1', 'S2-adaptive', fresh, ['--post_cc_maxsig', '--maxsig', '-1'], ['override', '--maxsig', '-1']),
    ('fresh_override_37', 'S2-adaptive', fresh, ['--post_cc_maxsig', '--maxsig', '37'], ['override', '--maxsig', '37']),
):
    out = runs / name
    out.mkdir()
    args = list(base)
    args[args.index('--o') + 1] = str(out / 'run')
    binary = root / 'builds' / build / 'bin/relion_refine_mpi'
    command = ['mpirun', '--allow-run-as-root', '-n', '3', str(binary), *args, '--auto_iter_max', '3', *extra]
    env = dict(os.environ, CUDA_MPS_PIPE_DIRECTORY=str(out / 'no-mps'))
    print(name, flush=True)
    with (out / 'mpi.log').open('w') as log:
        print(shlex.join(command), file=log, flush=True)
        subprocess.run(command, cwd=project, env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
    subprocess.run([sys.executable, str(checker), str(out), *verify], check=True)
