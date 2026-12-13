import hashlib,json,os,pathlib,subprocess,tempfile
BASE=pathlib.Path('/workspace/projects/RELION-opt');R=str(BASE/'github-publication.git');ROOT=pathlib.Path('/opt/relion-opt-tools/testbed')
IDENT={'GIT_AUTHOR_NAME':'Genis Valentin','GIT_AUTHOR_EMAIL':'78228920+genisvalentin@users.noreply.github.com','GIT_COMMITTER_NAME':'Genis Valentin','GIT_COMMITTER_EMAIL':'78228920+genisvalentin@users.noreply.github.com'}
def git(*a,data=None,env=None):return subprocess.check_output(['git','-C',R,*a],input=data,env={**os.environ,**IDENT,**(env or {})}).decode().strip()
parent=git('rev-parse','refs/heads/relion-opt');skip={'source','src','CMakeFiles','_deps','build','export','export-before-build','pydeps','site-packages','venv','.venv','__pycache__'};ext={'.py','.sh','.cu','.cuh','.cpp','.hpp','.h','.md','.cmake','.yaml','.yml','.patch','.diff'}
files=[]
for directory in ['tools','fixtures','l1bench','runs','reports']:
    for p in (ROOT/directory).rglob('*'):
        if p.is_file() and not p.is_symlink() and p.suffix in ext and not any(x.startswith('.export') or x in skip for x in p.relative_to(ROOT/directory).parts):files.append(p)
for name in ['OWNER.md','run_fast_refine.sh','gpu_lock.sh']:
    if (ROOT/name).is_file():files.append(ROOT/name)
records=[]
with tempfile.TemporaryDirectory(prefix='relion-harness-index-') as d:
    env={'GIT_INDEX_FILE':d+'/index'};git('read-tree',parent,env=env)
    for p in sorted(set(files)):
        payload=p.read_bytes();rel=str(p.relative_to(ROOT));name='development/testbed/'+rel;oid=git('hash-object','-w','--stdin',data=payload);mode='100755' if os.access(p,os.X_OK) else '100644';git('update-index','--add','--cacheinfo',mode,oid,name,env=env)
        records.append(dict(path=name,bytes=len(payload),sha256=hashlib.sha256(payload).hexdigest()))
    note='''# Historical development testbed sources\n\nThese are publication-time snapshots of the previously unversioned local testbed helpers, fixture recipes, experiment drivers and experimental source variants. They are preserved for reproducibility and historical context, not represented as current production code or as newly qualified experiments. Original absolute paths and experimental failures are deliberately retained.\n\nIncluded: source/script/documentation files under `tools`, `fixtures`, `l1bench`, `runs` and `reports`, plus the testbed ownership/locking/run wrappers. Excluded: raw STAR/particle/map datasets, generated outputs and maps, compiler binaries/objects, downloaded dependencies, exported source duplicates, build trees and caches. Fixture recipes still require the original datasets at their documented locations. Evidence and result decisions are in `docs/development` and `docs/audit`; no raw scientific data is distributed here.\n\nThe core measurement toolkit self-test was executed at publication against the retained local real benchmark dataset: **19/19 checks passed**. Temporary outputs were cleaned by the test's temporary-directory contexts. This does not newly qualify all historical drivers or rerun RELION GPU refinements.\n\nThe vault checker reports the inherited dirty E1 state/schema error documented in README-GitHub.md; that unrelated source note was preserved rather than silently repaired.\n'''
    for name,payload in [('development/README.md',note.encode()),('development/testbed-source-manifest.json',json.dumps(records,indent=2).encode())]:
        oid=git('hash-object','-w','--stdin',data=payload);git('update-index','--add','--cacheinfo','100644',oid,name,env=env)
    original=git('show','relion-opt-v16:README.md')
    banner='> **RELION optimization fork:** see [optimization/build instructions](README-opt.md), [development history](README-GitHub.md), and [releases](https://github.com/genisvalentin/relion/releases). This is not an upstream RELION release.\n\n'
    oid=git('hash-object','-w','--stdin',data=(banner+original+'\n').encode());git('update-index','--add','--cacheinfo','100644',oid,'README.md',env=env)
    tree=git('write-tree',env=env)
sha=git('commit-tree',tree,'-p',parent,data=b'docs: preserve historical testbed sources and expose fork navigation\n');git('update-ref','refs/heads/relion-opt',sha,parent)
(BASE/'github-harness-manifest.json').write_text(json.dumps(dict(files=len(records),bytes=sum(r['bytes'] for r in records),commit=sha,records=records),indent=2));print('Preserved harness sources:',len(records),'bytes:',sum(r['bytes'] for r in records),'commit:',sha)
