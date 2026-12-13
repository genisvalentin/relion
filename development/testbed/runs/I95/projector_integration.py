#!/usr/bin/env python3
"""I95 shared-projector integration: BG L3 small-build concurrency plus MB smoke."""
import os,pathlib,subprocess,json,re
T=pathlib.Path('/opt/relion-opt-tools/testbed');D=T/'runs/I95/projector-integration';B=T/'builds/I95proj'
D.mkdir(exist_ok=False)
assert (B/'source.sha').read_text().strip()=='844ae2e7663fca59d60720e5f168a4a3e1316083'
subprocess.run(['sha256sum','-c','executables.sha256'],cwd=B,check=True)
subprocess.run(['python3',str(T/'tools/clean_runs.py'),'--min-free-gb','60'],check=True)
for on in [0,1]:
    arm=D/f'BG{on}';arm.mkdir()
    env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env.update(RELION_BIN=str(B/'bin'),OUTDIR=str(arm/'run'),NTHREADS='8',RELION_MSTEP_TIMERS='1',RELION_I95_PROJECTOR_ADMISSION=str(on))
    (arm/'env.json').write_text(json.dumps(env,indent=2))
    with (arm/'run.log').open('w') as f:
        p=subprocess.run(['flock','-x','/tmp/relion-opt-build-or-bench.lock',str(T/'gpu_lock.sh'),'bash',str(T/'fixtures/L3.sh')],cwd=T,env=env,stdout=f,stderr=subprocess.STDOUT)
    text=(arm/'run.log').read_text(errors='replace');assert p.returncode==0 and 'EXIT_CODE 0' in text
    if on:assert 'P: GPU concurrent admission' in text and 'P: CPU memory fallback' not in text
    for cmd,name in [(['bash','tools/postproc.sh',str(arm/'run')],'postprocess.log'),(['python3','tools/fsc_metrics.py','--gate','runs/L3/baseline_pad1',str(arm/'run')],'gate.txt'),(['python3','tools/refine_report.py','table',str(arm),'--md',str(arm/'iterations.md'),'--json',str(arm/'iterations.json')],'table.log')]:
        with (arm/name).open('w') as f:subprocess.run(cmd,cwd=T,stdout=f,stderr=subprocess.STDOUT,check=True)
    print(f'BG{on}',re.search(r'WALL_SECONDS .*',text)[0],(arm/'gate.txt').read_text(),flush=True)
    subprocess.run(['python3','tools/clean_runs.py','--apply',str(arm)],cwd=T,check=True)
env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
with (D/'mbsmoke.log').open('w') as f:
    subprocess.run(['flock','-x','/tmp/relion-opt-build-or-bench.lock',str(T/'gpu_lock.sh'),'python3','-u','runs/I66/l3.py',str(D/'mbsmoke'),'--build','I95proj','--updates','1'],cwd=T,env=env,stdout=f,stderr=subprocess.STDOUT,check=True)
assert 'L2_CANDIDATE_FIRST_UPDATE_PASS' in (D/'mbsmoke.log').read_text()
subprocess.run(['python3','tools/clean_runs.py','--apply',str(D/'mbsmoke')],cwd=T,check=True)
print('INTEGRATION_PASS',flush=True)
