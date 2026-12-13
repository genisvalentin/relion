"""Screen the 0.5-degree resolution-based angular schedule without the post-CC cap on the accepted 30k ribosome baseline."""
import os,re,shlex,subprocess as sp,sys
from pathlib import Path
root=Path(__file__).resolve().parents[2]
r=Path(__file__).resolve().parent
base=root/'runs/EMPIAR-10028/baseline-30k-r1'
data=root/'datasets/EMPIAR-10028/30k'
out=r/'angle-0.5-r1'
env=os.environ.copy()
for k in tuple(env):
    if k.startswith('RELION_') or k=='GPU_LOCK_ALLOW_BUSY':env.pop(k)
env.update(CUDA_MPS_PIPE_DIRECTORY=str(out/'no-mps'), TMPDIR=str(out/'tmp'), LD_LIBRARY_PATH='/opt/cuda/current/lib64:'+env.get('LD_LIBRARY_PATH',''), PYTHONPATH=str(root/'runs/A1/pydeps'))
cmd=shlex.split((base/'command.sh').read_text()); assert cmd[:5]==['mpirun','--allow-run-as-root','-n','3',str(root/'builds/S2-adaptive/bin/relion_refine_mpi')]
log=(base/'refine.log').read_text(); assert re.search(r'^EXIT_CODE 0$',log,re.M) and 'CUDA-ACC=single' in log
assert Path(cmd[cmd.index('--i')+1])==base/'subset.star' and cmd[cmd.index('--ref')+1]=='reference.mrc'
for m in ('--maximum_angular_sampling','--auto_resol_angles','--post_cc_maxsig','--maxsig'):assert m not in cmd
sha=root/'runs/S1S2-repeat.DlkHS6/binary.sha256'
sp.run(['sha256sum','-c',str(sha)],check=True);sp.run(['sha256sum','-c','reference.sha256'],cwd=data,check=True);sp.run(['sha256sum','-c',str(base/'converted-star.sha256')],check=True)
# Inherit the full, verified control command; the output path and the two angular switches are the only changes.
cmd[cmd.index('--o')+1]=str(out/'run');cmd+=['--maximum_angular_sampling','0.5','--auto_resol_angles']
post=shlex.split((base/'pp/postprocess.star').read_text().splitlines()[1][2:]); assert post[post.index('--mask')+1]==str(data/'mask.mrc')
post[post.index('--i')+1]=str(out/'run_half1_class001_unfil.mrc');post[post.index('--o')+1]=str(out/'pp/postprocess')
assert '--post_cc_maxsig' not in cmd and '--maxsig' not in cmd
if sys.argv[1:] == ['--preflight']:
    print('PREFLIGHT_OK', shlex.join(cmd), flush=True)
    raise SystemExit(0)
assert not sys.argv[1:]
out.mkdir();(out/'tmp').mkdir();(out/'pp').mkdir();(out/'command.sh').write_text(shlex.join(cmd)+'\n')
lock=['flock','/tmp/relion-opt-build-or-bench.lock']
with (out/'refine.log').open('w') as f:
    # Start the timer only after acquiring both benchmark locks.
    timer='import subprocess,sys,time; start=time.monotonic(); rc=subprocess.call(sys.argv[1:]); print(f"WALL_SECONDS {time.monotonic()-start:.3f}\\nEXIT_CODE {rc}",flush=True); sys.exit(rc)'
    inner=['python3','-c',timer,*cmd]
    sp.run([*lock,str(root/'gpu_lock.sh'),*inner],check=True,stdout=f,stderr=sp.STDOUT,env=env,cwd=data)
for h in (1,2):assert (out/f'run_half{h}_class001_unfil.mrc').stat().st_size==(base/f'run_half{h}_class001_unfil.mrc').stat().st_size
s=(out/'refine.log').read_text();assert 'CUDA-ACC=single' in s and re.search(r'^EXIT_CODE 0$',s,re.M)
ang=lambda x:[float(v) for v in re.findall(r'OrientationalSampling=\s*([0-9.]+)',x)]
wall=lambda x:re.search(r'^WALL_SECONDS (\S+)$',x,re.M)[1]
engaged='Post-CC global iteration 2: coarse maxsig 100' in s
state=f'wall baseline -> candidate: {wall(log)} -> {wall(s)} s\nfinest sampling: {min(ang(log))} -> {min(ang(s))} degrees\npost-CC cap absent: {not engaged}\n'
(out/'schedule.txt').write_text(state);print(state,flush=True)
with (out/'postproc.log').open('w') as f:sp.run([*lock,'/opt/relion-opt-tools/relion-fixed/bin/relion_postprocess',*post],check=True,stdout=f,stderr=sp.STDOUT,env=env,cwd=data)
sp.run(['sha256sum','-c',str(sha)],check=True)
with (out/'gate.txt').open('w') as f:rc=sp.run(['python3',str(root/'tools/fsc_metrics.py'),'--gate',str(base),str(out)],stdout=f,env=env).returncode
print((out/'gate.txt').read_text(),flush=True)
raise SystemExit(0 if not engaged and min(ang(s))>min(ang(log)) and rc==0 else 1)
