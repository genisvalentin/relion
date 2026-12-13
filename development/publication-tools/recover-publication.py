import json,pathlib,subprocess
R='/workspace/projects/RELION-opt/github-publication.git'
repos={'source':'/opt/relion-opt-tools/testbed/src/relion','live':'/workspace/projects/RELION-opt/RELION-CUDA-Development','audit':'/workspace/projects/RELION-opt/RELION-CUDA-Audit'}
report={}
for name,path in repos.items():
    p=subprocess.run(['git','-C',path,'fsck','--full','--no-reflogs','--unreachable'],capture_output=True,text=True,check=True)
    records=[]
    for line in p.stdout.splitlines():
        parts=line.split()
        if len(parts)!=3 or parts[1] not in ('commit','tag'):continue
        _,kind,sha=parts
        ref=('refs/heads/development-history/recovered/'+name+'/' if kind=='commit' else 'refs/tags/development-history/recovered/'+name+'/')+sha[:12]
        desc=subprocess.check_output(['git','-C',path,'show','-s','--format=%s',sha],text=True).strip()
        subprocess.run(['git','-C',R,'fetch','--quiet','--no-tags',path,sha+':'+ref],check=True)
        records.append(dict(kind=kind,sha=sha,ref=ref,description=desc))
    report[name]=records
p=pathlib.Path('/workspace/projects/RELION-opt/github-recovered-history.json');p.write_text(json.dumps(report,indent=2))
print(json.dumps({k:len(v) for k,v in report.items()}));print(p)
