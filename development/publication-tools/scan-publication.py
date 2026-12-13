import json,pathlib,re,subprocess
R='/workspace/projects/RELION-opt/github-publication.git'
def git(*a):return subprocess.check_output(['git','-C',R,*a])
objects=git('rev-list','--objects','--branches','--tags','--not','--remotes=upstream').decode().splitlines()
paths={}; ids=[]
for row in objects:
    oid,_,path=row.partition(' ');paths[oid]=path;ids.append(oid)
meta=subprocess.run(['git','-C',R,'cat-file','--batch-check=%(objectname) %(objecttype) %(objectsize)'],input=('\n'.join(ids)+'\n').encode(),stdout=subprocess.PIPE,check=True).stdout.decode().splitlines()
blobs=[x.split() for x in meta if ' blob ' in x]
scannable=[x.split() for x in meta if any(' '+kind+' ' in x for kind in ('blob','commit','tag'))]
pats={'private-key':rb'-----BEGIN (?:OPENSSH |RSA |EC |DSA )?PRIVATE KEY-----','github-token':rb'\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{50,})\b','aws-access-key':rb'\bAKIA[A-Z0-9]{16}\b','credential-url':rb'https?://[^\s/:@]{1,80}:[^\s/@]{8,}@github\.com'}
findings=[]; large=[]
p=subprocess.Popen(['git','-C',R,'cat-file','--batch'],stdin=subprocess.PIPE,stdout=subprocess.PIPE)
for oid,kind,size in scannable:
    if int(size)>50*1024*1024:large.append({'oid':oid,'path':paths.get(oid),'bytes':int(size)})
    p.stdin.write((oid+'\n').encode());p.stdin.flush()
    header=p.stdout.readline(); data=p.stdout.read(int(size));p.stdout.read(1)
    for name,pat in pats.items():
        if re.search(pat,data): findings.append({'oid':oid,'path':paths.get(oid),'kind':name})
p.stdin.close();p.wait()
report={'objects_scanned':len(ids),'content_objects_scanned':len(scannable),'blobs_scanned':len(blobs),'credential_findings':findings,'large_blobs':large}
path=pathlib.Path('/workspace/projects/RELION-opt/github-security-scan.json');path.write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))
if findings or any(x['bytes']>100*1024*1024 for x in large):raise SystemExit(1)
