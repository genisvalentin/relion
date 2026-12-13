import collections, json, pathlib, re, subprocess
V=pathlib.Path('/workspace/projects/RELION-opt/RELION-CUDA-Development')
def git(*args): return subprocess.check_output(['git','-C',str(V),*args],text=True).strip()
issues=[]
for p in sorted((V/'Issues').glob('*.md')):
    t=p.read_text(); fm=t.split('---',2)[1] if t.startswith('---') else ''
    def field(k):
        m=re.search(r'^'+re.escape(k)+r':\s*(.*)$',fm,re.M)
        return m.group(1).strip().strip('\"') if m else ''
    issues.append(dict(path=str(p.relative_to(V)),id=field('id'),title=field('title'),state=field('state'),decision=field('decision'),bytes=len(t.encode())))
t=(V/'06-Releases.md').read_text()
sections=re.split(r'(?m)^## (v\d+) — (relion-opt-v\d+)\s*\n',t)
releases=[]
for i in range(1,len(sections),3):
    v,tag,body=sections[i:i+3]
    releases.append(dict(version=v,tag=tag,body=body.strip()))
result=dict(vault_head=git('rev-parse','HEAD'),issues=issues,releases=releases)
p=V.parent/'github-record-inventory.json'; p.write_text(json.dumps(result,indent=2))
print('issues',len(issues),'states',dict(collections.Counter(x['state'] for x in issues)))
print('releases',len(releases),[x['tag'] for x in releases])
print('unusual states',[x['id']+':'+x['state'] for x in issues if x['state'] not in ('ready','active','blocked','closed','tracking','parked','backlog')])
print('inventory',p)
