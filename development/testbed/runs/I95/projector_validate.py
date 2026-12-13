#!/usr/bin/env python3
"""Pinned I95 projector validation. smoke first; full interleaved same-binary campaign.
Deletes each run's intermediates immediately after recording table/gates.
"""
import os,pathlib,subprocess,json,re,sys,hashlib,time
T=pathlib.Path('/opt/relion-opt-tools/testbed'); B=T/'builds/I95proj'
SHA='844ae2e7663fca59d60720e5f168a4a3e1316083'
mode=sys.argv[1]; assert mode in ('smoke','full')
D=T/f'runs/I95/projector-{mode}'; D.mkdir(exist_ok=False)
assert (B/'source.sha').read_text().strip()==SHA
subprocess.run(['sha256sum','-c','executables.sha256'],cwd=B,check=True)
F=T/'runs/I62/fixture-288-r2'
for p in [F/'particles.star',F/'reference.mrc',F/'mask_lsu.mrc']:
    assert p.is_file(),p
NAT=T/'runs/I95/p0/NAT.1'; G=T/'runs/I95/p1/G.1'
if mode=='full':
    for root in (NAT,G):
        for suffix in ['data.star','model.star']+[f'class{i:03d}.mrc' for i in range(1,5)]:
            assert (root/f'run_it025_{suffix}').is_file(),root/suffix
assert pathlib.Path('/sys/class/power_supply/AC/online').read_text().strip()=='1'
subprocess.run(['python3',str(T/'tools/clean_runs.py'),'--min-free-gb','60'],check=True)
rows=[]
def clean(run,keep_final=False,it=25):
    deleted=[]
    for p in run.iterdir():
        if re.search(r'\.mrc$|_data\.star$|_it\d+_(model|sampling)\.star$',p.name):
            if keep_final and p.name.startswith(f'run_it{it:03d}_'): continue
            deleted.append(str(p));p.unlink()
    (run.parent/'deleted-paths.json').write_text(json.dumps(deleted,indent=2))
def score(a,b,it,label,gate=False):
    p=subprocess.run(['python3',str(T/'runs/I95/cls_floor.py'),str(a),str(b),str(it)],capture_output=True,text=True,check=True)
    (D/(label+'.txt')).write_text(p.stdout);print(p.stdout,flush=True)
    if gate:
        agreement=float(re.search(r'= ([\d.]+)%',p.stdout)[1])
        main=next(s for s in p.stdout.splitlines() if 'class 2<->' in s)
        m=re.search(r'occupancy ([\d.]+) / ([\d.]+)  res ([\d.]+) / ([\d.]+).*rel-RMS ([\deE.+-]+)',main)
        assert agreement>=97.3 and abs(float(m[1])-float(m[2]))<=.005 and float(m[3])==float(m[4]) and float(m[5])<=.011,p.stdout
    return p.stdout
arms=[('off',0,8,2,True),('on',1,8,2,True)] if mode=='smoke' else [('A1',0,8,25,False),('B1',1,8,25,False),('B2',1,8,25,False),('A2',0,8,25,False),('B12',1,12,25,False),('B16',1,16,25,False)]
for name,on,j,it,diag in arms:
    arm=D/name;arm.mkdir();run=arm/'run'
    env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env.update(RELION_BIN=str(B/'bin'),OUTDIR=str(run),ITER=str(it),GPU_FLAGS='--gpu 0',NTHREADS=str(j),RELION_I95_SKIPALIGN_GPU='1',RELION_I95_PROJECTOR_ADMISSION=str(on))
    if diag:env['RELION_MSTEP_TIMERS']='1'
    (arm/'env.json').write_text(json.dumps(env,indent=2))
    with (arm/'run.log').open('w') as f:
        p=subprocess.Popen(['flock','-x','/tmp/relion-opt-build-or-bench.lock',str(T/'gpu_lock.sh'),'bash',str(T/'fixtures/RIBCLS.sh')],cwd=T,env=env,stdout=f,stderr=subprocess.STDOUT)
        mon=subprocess.Popen(['bash',str(T/'tools/runmon.sh'),str(arm/'runmon.csv'),str(p.pid)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        rc=p.wait();mon.wait(timeout=20)
    text=(arm/'run.log').read_text(errors='replace')
    assert rc==0 and 'EXIT_CODE 0' in text,text[-4000:]
    if diag:
        test=subprocess.run(['python3',str(T/'src/wt/I95/tests/test_i95_projector_admission.py'),str(arm/'run.log')],capture_output=True,text=True)
        (arm/'regression.txt').write_text(test.stdout+test.stderr)
        assert test.returncode==(0 if on else 1),test.stdout+test.stderr
        if on:
            assert 'P: CPU memory fallback' not in text
            # Without split halves, each follower builds two classes and receives two.
            assert len(re.findall(r'P: GPU serialized admission.*calls 4',text))==2
    report=subprocess.run(['python3',str(T/'tools/refine_report.py'),'table',str(arm),'--md',str(arm/'iterations.md'),'--json',str(arm/'iterations.json')],capture_output=True,text=True)
    (arm/'report.log').write_text(report.stdout+report.stderr)
    assert report.returncode==0,report.stderr
    row={'arm':name,'admission':on,'j':j,'iterations':it,'wall_s':float(re.search(r'WALL_SECONDS ([\d.]+)',text)[1]),'source_sha':SHA}
    rows.append(row);(D/'summary.json').write_text(json.dumps(rows,indent=2));print(json.dumps(row),flush=True)
    if mode=='smoke':
        if on:
            score(D/'off/run',run,2,'smoke-map-comparison')
            p=subprocess.run(['python3',str(T/'runs/I95/cls_partcmp.py'),str(D/'off/run'),str(run),'2'],capture_output=True,text=True,check=True)
            (D/'particles.txt').write_text(p.stdout);print(p.stdout,flush=True)
            clean(D/'off/run');clean(run)
        else:clean(run,True,2)
    else:
        score(NAT,run,25,name+'-native',True)
        score(G,run,25,name+'-old-gpu')
        if name=='A1':clean(run,True)
        else:
            score(D/'A1/run',run,25,name+'-A1')
            clean(run)
if mode=='full':clean(D/'A1/run')
print('CAMPAIGN_PASS',mode,flush=True)
