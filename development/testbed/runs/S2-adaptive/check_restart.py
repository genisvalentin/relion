"""MPI checkpoint/precedence smoke cases; launch under both benchmark locks."""
from pathlib import Path
import os, shlex, sys, subprocess as sp
import importlib.util
root = Path(__file__).resolve().parents[2]
work = root/'runs/S2-adaptive'
spec = importlib.util.spec_from_file_location('check',root/'src/wt/S2-adaptive/tests/check_post_cc_maxsig.py')
check = importlib.util.module_from_spec(spec); spec.loader.exec_module(check)
bin = root/'builds/S2-adaptive/bin/relion_refine_mpi'
project = Path('/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults')
for case, extra, effective, written_arg in [('resume', [], 100, -1), ('override_minus1',['--maxsig','-1'],None,-1), ('override_37',['--maxsig','37'],37,37)]:
    out = work/case; out.mkdir(exist_ok=False)
    cmd = ['mpirun','--allow-run-as-root','-n','3',str(bin),'--continue',str(work/'on/run_it001_optimiser.star'),'--auto_iter_max','3','--o',str(out/'run'),'--preread_images','--dont_combine_weights_via_disc','--pool','30','--j','4','--gpu','0',*extra]
    env = dict(os.environ, CUDA_MPS_PIPE_DIRECTORY=str(out/'no-mps'))
    with (out/'mpi.log').open('w') as log:
        print(shlex.join(cmd),file=log,flush=True);sp.run(cmd,cwd=project,env=env,stdout=log,stderr=sp.STDOUT,check=True)
    for iteration in (2,3):
        counts = list(check.significant_counts(out/f'run_it{iteration:03}_data.star'))
        peak=max(counts)
        print(case,iteration,len(counts),peak,flush=True)
        assert len(counts)==4501
        assert peak == effective if (effective is not None and (iteration==2 or written_arg>0)) else peak>100
    s = (out/'run_it002_optimiser.star').read_text().splitlines(); v={l.split()[0]:l.split()[1] for l in s if l.startswith('_rln')}
    assert int(v['_rlnMaximumSignificantPoses'])==written_arg
    assert int(v.get('_rlnDoPostCcMaxSig',0))==(case=='resume')
