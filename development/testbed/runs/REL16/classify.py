#!/usr/bin/env python3
"""Installed v16 archive: actual default classification and rollback/dispatch checks.
Caller holds the shared build/benchmark lock. No tag/publication on failure.
"""
import json,os,pathlib,re,subprocess,sys
T=pathlib.Path('/opt/relion-opt-tools/testbed');R=pathlib.Path(sys.argv[1]);F=T/'runs/I62/fixture-288-r2'
NAT=T/'runs/I95/p0/NAT.1';G=T/'runs/I95/p1/G.1'
def preflight():
    for x in ('particles.star','particles.mrcs','reference.mrc','mask_lsu.mrc'):
        assert (F/x).is_file(),F/x
    for root in (NAT,G):
        for x in ['data.star','model.star']+[f'class{k:03d}.mrc' for k in range(1,5)]:assert (root/f'run_it025_{x}').is_file(),root/x
    bg=pathlib.Path('/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults')
    for x in ('Extract/job018/particles.star','Class3D/job016/run_it025_class001_box256.mrc'):assert (bg/x).is_file()
    sys.path.insert(0,str(T/'runs/I62'));import replay288 as replay
    for folder,manifest in ((replay.FIXTURE,'inputs.sha256'),(replay.CAMPAIGN,'restart.sha256')):
        subprocess.run(['sha256sum','-c','--quiet',manifest],cwd=folder,check=True)
    print('V16_FIXTURE_PREFLIGHT_PASS',flush=True)
preflight()
if '--preflight' in sys.argv:sys.exit(0)
D=R/'classification';D.mkdir(exist_ok=False)
A=R/'export/relion-opt-v16';B=R/'install/bin';rows=[]
def run(n,it,vars=None,gpu=True,extra=''):
    arm=D/n;arm.mkdir();out=arm/'run'
    env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env.update(RELION_BIN=str(B),OUTDIR=str(out),ITER=str(it),NTHREADS='8',NRANKS='3',GPU_FLAGS='--gpu 0' if gpu else '',EXTRA_FLAGS=extra)
    env.update(vars or {});(arm/'env.json').write_text(json.dumps(env,indent=2))
    with (arm/'run.log').open('w') as f:
        p=subprocess.Popen([str(T/'gpu_lock.sh'),'bash',str(T/'fixtures/RIBCLS.sh')],cwd=T,env=env,stdout=f,stderr=subprocess.STDOUT)
        mon=subprocess.Popen(['bash',str(T/'tools/runmon.sh'),str(arm/'runmon.csv'),str(p.pid)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        rc=p.wait();mon.wait(timeout=20)
    text=(arm/'run.log').read_text(errors='replace');assert rc==0 and 'EXIT_CODE 0' in text,text[-5000:]
    expected='cpu' if n in ('cpu-optout','no-gpu','skip-rotate') else 'gpu'
    with (arm/'dispatch.txt').open('w') as f:subprocess.run(['python3',str(A/'tests/check_i95_dispatch.py'),expected,str(arm/'run.log')],stdout=f,stderr=subprocess.STDOUT,check=True)
    assert 'RELION version: 5.1.1-relion-opt-v16' in text
    subprocess.run(['python3',str(T/'tools/refine_report.py'),'table',str(arm),'--md',str(arm/'iterations.md'),'--json',str(arm/'iterations.json')],stdout=subprocess.DEVNULL,check=True)
    row={'arm':n,'iterations':it,'wall_s':float(re.search(r'WALL_SECONDS ([\d.]+)',text)[1]),'dispatch':expected}
    rows.append(row);(D/'summary.json').write_text(json.dumps(rows,indent=2));print(json.dumps(row),flush=True)
    return out,arm,text
# Default is genuinely unset: no RELION_I95_SKIPALIGN_GPU nor admission override.
out,arm,text=run('default',25)
for ref,label in ((NAT,'native'),(G,'prior-gpu')):
    p=subprocess.run(['python3',str(T/'runs/I95/cls_floor.py'),str(ref),str(out),'25'],capture_output=True,text=True,check=True)
    (arm/(label+'.txt')).write_text(p.stdout);print(p.stdout,flush=True)
    if label=='native':
        agree=float(re.search(r'= ([\d.]+)%',p.stdout)[1]);main=next(s for s in p.stdout.splitlines() if 'class 2<->' in s)
        m=re.search(r'occupancy ([\d.]+) / ([\d.]+)  res ([\d.]+) / ([\d.]+).*rel-RMS ([\deE.+-]+)',main)
        assert agree>=97.3 and abs(float(m[1])-float(m[2]))<=.005 and float(m[3])==float(m[4]) and float(m[5])<=.011,p.stdout
subprocess.run(['python3',str(T/'tools/clean_runs.py'),'--apply',str(arm)],check=True)
# Short positive admission check plus old-policy regression, with real counters.
for n,opts in [('gpu-diag',{'RELION_MSTEP_TIMERS':'1'}),('old-admission',{'RELION_MSTEP_TIMERS':'1','RELION_I95_PROJECTOR_ADMISSION':'0'}),('cpu-optout',{'RELION_I95_SKIPALIGN_GPU':'0'}),('no-gpu',{}),('skip-rotate',{})]:
    out,arm,text=run(n,2 if n!='no-gpu' and n!='skip-rotate' else 1,opts,gpu=n!='no-gpu',extra='--skip_rotate' if n=='skip-rotate' else '')
    if n=='gpu-diag':
        assert 'P: CPU memory fallback' not in text
        assert len(re.findall(r'P: GPU serialized admission.*calls 4',text))==2
        subprocess.run(['python3',str(A/'tests/test_i95_projector_admission.py'),str(arm/'run.log')],check=True)
    if n=='old-admission':assert 'P: CPU memory fallback' in text
    subprocess.run(['python3',str(T/'tools/clean_runs.py'),'--apply',str(arm)],check=True)
print('V16_CLASSIFICATION_PASS',flush=True)
