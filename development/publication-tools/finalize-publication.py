import json,os,pathlib,subprocess,tempfile
BASE=pathlib.Path('/workspace/projects/RELION-opt');R=str(BASE/'github-publication.git');V=BASE/'RELION-CUDA-Development'
IDENT={'GIT_AUTHOR_NAME':'Genis Valentin','GIT_AUTHOR_EMAIL':'78228920+genisvalentin@users.noreply.github.com','GIT_COMMITTER_NAME':'Genis Valentin','GIT_COMMITTER_EMAIL':'78228920+genisvalentin@users.noreply.github.com'}
def git(*a,data=None,env=None):return subprocess.check_output(['git','-C',R,*a],input=data,env={**os.environ,**IDENT,**(env or {})}).decode().strip()
migration=json.loads((BASE/'github-migration.json').read_text());assert migration['verified_totals']['issues']==142 and migration['verified_totals']['releases']==16
parent=git('rev-parse','refs/heads/relion-opt');oldlive=git('rev-parse','refs/heads/development-history/live/main')
with tempfile.TemporaryDirectory(prefix='relion-final-index-') as d:
    env={'GIT_INDEX_FILE':d+'/index'};git('read-tree',oldlive,env=env)
    for name in ['04-Backlog.md','08-GitHub-Publication.md','github-migration.json']:
        p=V/name;assert p.exists();oid=git('hash-object','-w','--stdin',data=p.read_bytes());git('update-index','--add','--cacheinfo','100644',oid,name,env=env)
    live_tree=git('write-tree',env=env)
live=git('commit-tree',live_tree,'-p',oldlive,data=b'docs: record verified GitHub history, issue and release migration\n');git('update-ref','refs/heads/development-history/live/main',live,oldlive)
with tempfile.TemporaryDirectory(prefix='relion-final-index-') as d:
    env={'GIT_INDEX_FILE':d+'/index'};git('read-tree',parent,env=env)
    added={}
    for name in ['04-Backlog.md','08-GitHub-Publication.md','github-migration.json']:
        added['docs/development/'+name]=(V/name).read_bytes()
    for name in ['github-migration.json','github-record-inventory.json','github-publication-manifest.json','github-ref-verification.json','github-recovered-history.json','github-security-scan.json','github-test-verification.json','github-record-verification.json']:
        added['docs/'+name]=(BASE/name).read_bytes()
    for name in ['inventory-publication.py','recover-publication.py','scan-publication.py','prepare-publication.py','preserve-harness.py','migrate-github-records.py','verify-github-refs.py','verify-github-records.py','finalize-publication.py']:
        added['development/publication-tools/'+name]=(BASE/name).read_bytes()
    readme=git('show',parent+':development/README.md').replace('Temporary outputs were cleaned by the test\'s temporary-directory contexts.','Temporary outputs were cleaned after verification (temporary-directory contexts plus explicit dry-run cleanup).')
    added['development/README.md']=(readme+'\n').encode()
    for name,payload in added.items():
        oid=git('hash-object','-w','--stdin',data=payload);git('update-index','--add','--cacheinfo','100644',oid,name,env=env)
    tree=git('write-tree',env=env)
sha=git('commit-tree',tree,'-p',parent,'-p',live,data=b'docs: finalize verified GitHub issues, releases and publication mappings\n');git('update-ref','refs/heads/relion-opt',sha,parent)
print(json.dumps(dict(publication_commit=sha,live_history_commit=live,files_added_or_updated=len(added)),indent=2))
