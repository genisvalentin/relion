#!/usr/bin/env python3
"""I95 diagnostic: same binary, only semaphore scope changes; not scored performance."""
import os, pathlib, subprocess, json, re
T=pathlib.Path('/opt/relion-opt-tools/testbed')
D=T/'runs/I95/projector-probe'
D.mkdir(exist_ok=False)
subprocess.run(['python3',str(T/'tools/clean_runs.py'),'--min-free-gb','60'],check=True)
B=T/'builds/I95h'
subprocess.run(['sha256sum','-c','executables.sha256'],cwd=B,check=True)
assert (B/'source.sha').read_text().strip()=='96888b50aa03769318bb68193a192864576e349d'
rows=[]
for name,narrow in [('default','1'),('serialized','0')]:
    env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env.update(RELION_BIN=str(B/'bin'),OUTDIR=str(D/name),ITER='2',GPU_FLAGS='--gpu 0',RELION_I95_SKIPALIGN_GPU='1',RELION_MSTEP_TIMERS='1',RELION_I49_SEMNARROW=narrow)
    (D/(name+'.env.json')).write_text(json.dumps(env,indent=2))
    with (D/(name+'.log')).open('w') as f:
        p=subprocess.run(['flock','-x','/tmp/relion-opt-build-or-bench.lock',str(T/'gpu_lock.sh'),'bash',str(T/'fixtures/RIBCLS.sh')],cwd=T,env=env,stdout=f,stderr=subprocess.STDOUT)
    text=(D/(name+'.log')).read_text(errors='replace')
    assert p.returncode==0 and 'EXIT_CODE 0' in text, text[-4000:]
    row={'arm':name,'summary':[s for s in text.splitlines() if re.search(r'WALL_SECONDS|EXIT_CODE|MSTEP rank=[12] P:',s)]}
    rows.append(row)
    (D/'summary.json').write_text(json.dumps(rows,indent=2))
    print(json.dumps(row),flush=True)
# Compare per-particle outputs before freeing all generated maps/data.
with (D/'particle-compare.txt').open('w') as f:
    subprocess.run(['python3',str(T/'runs/I95/cls_partcmp.py'),str(D/'default'),str(D/'serialized'),'2'],cwd=T,stdout=f,stderr=subprocess.STDOUT,check=True)
for name in ['default','serialized']:
    subprocess.run(['python3',str(T/'tools/clean_runs.py'),'--apply',str(D/name)],check=True)
print('PROBE_DONE',flush=True)
