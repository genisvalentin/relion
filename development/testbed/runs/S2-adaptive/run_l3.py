#!/usr/bin/env python3
"""Called under BOTH flock /tmp/relion-opt-build-or-bench.lock and gpu_lock.sh."""
from pathlib import Path
import os, shlex, subprocess as sp, sys, time
mode = sys.argv[1]
assert mode in ('off', 'on')
root = Path(__file__).resolve().parents[2]
runs = root / 'runs/S2-adaptive'
assert (runs/'build.log').read_text().rstrip().endswith('BUILD_EXIT=0')
project = Path('/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults')
bin = root/'builds/S2-adaptive/bin/relion_refine_mpi'
out = runs/mode
out.mkdir(exist_ok=False)
pinned = root/'runs/L3/baseline_pad1/run_it001_optimiser.star'
args = shlex.split(next(l[2:] for l in pinned.read_text().splitlines() if l.startswith('# --o ')))
args[args.index('--o')+1] = str(out/'run')
assert args[args.index('--gpu')+1]=='0' and args[args.index('--j')+1]=='4' and '--maxsig' not in args
if mode=='on': args.append('--post_cc_maxsig')
cmd = ['mpirun','--allow-run-as-root','-n','3',str(bin),*args]
# A nonexistent private pipe path also precludes accidentally joining a default MPS daemon.
env = dict(os.environ, CUDA_MPS_PIPE_DIRECTORY=str(out/'no-mps'), LD_LIBRARY_PATH='/opt/cuda/current/lib64:'+os.environ.get('LD_LIBRARY_PATH',''))
apps = sp.check_output(['nvidia-smi','--query-compute-apps=pid,process_name','--format=csv,noheader'],text=True).strip()
if apps: raise RuntimeError('GPU not idle: '+apps)
print('MPS_PIPE',env['CUDA_MPS_PIPE_DIRECTORY'],'CMD', shlex.join(cmd),flush=True)
with (runs/(mode+'_gpu.csv')).open('w') as telemetry:
    logger = sp.Popen(['nvidia-smi','--query-gpu=timestamp,clocks.sm,temperature.gpu,power.draw,utilization.gpu,memory.used','--format=csv','-lms','500'],stdout=telemetry)
    try:
        t = time.monotonic(); result = sp.run(cmd,cwd=project,env=env); elapsed = time.monotonic()-t
        print(f'WALL_SECONDS {elapsed:.3f}\nEXIT_CODE {result.returncode}',flush=True)
        result.check_returncode()
    finally:
        logger.terminate(); logger.wait()
sp.run(['bash',str(root/'tools/postproc.sh'),str(out)],env=env,check=True)
sp.run(['python',str(root/'tools/fsc_metrics.py'),str(root/'runs/L3/baseline_pad1'),str(out)],check=True)
sp.run(['python',str(root/'src/wt/S2-adaptive/tests/check_post_cc_maxsig.py'),str(out),mode],check=True)
