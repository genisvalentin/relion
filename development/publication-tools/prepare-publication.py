import hashlib,json,os,pathlib,subprocess,tarfile,tempfile
BASE=pathlib.Path('/workspace/projects/RELION-opt'); R=str(BASE/'github-publication.git'); V=BASE/'RELION-CUDA-Development'; A=BASE/'RELION-CUDA-Audit'
IDENT={'GIT_AUTHOR_NAME':'Genis Valentin','GIT_AUTHOR_EMAIL':'78228920+genisvalentin@users.noreply.github.com','GIT_COMMITTER_NAME':'Genis Valentin','GIT_COMMITTER_EMAIL':'78228920+genisvalentin@users.noreply.github.com'}
def git(*args,data=None,env=None,cwd=R):
    return subprocess.check_output(['git','-C',str(cwd),*args],input=data,env={**os.environ,**IDENT,**(env or {})}).decode().strip()
def commit(tree,parents,message):
    args=['commit-tree',tree]
    for p in parents:args+=['-p',p]
    return git(*args,data=(message+'\n').encode())
def snapshot(path,ref):
    head=git('rev-parse','HEAD',cwd=path)
    with tempfile.TemporaryDirectory(prefix='relion-publish-index-') as d:
        env={'GIT_INDEX_FILE':d+'/index'};git('read-tree',head,env=env)
        changed=git('diff','--name-only','HEAD',cwd=path).splitlines()+git('ls-files','--others','--exclude-standard',cwd=path).splitlines()
        changes=[]
        for name in sorted(set(changed)):
            if name.startswith('.obsidian/'):continue
            p=path/name
            if not p.exists():git('update-index','--force-remove','--',name,env=env);changes.append(name);continue
            if not p.is_file():continue
            blob=git('hash-object','-w','--stdin',data=p.read_bytes())
            mode='100755' if os.access(p,os.X_OK) else '100644'
            git('update-index','--add','--cacheinfo',mode,blob,name,env=env);changes.append(name)
        tree=git('write-tree',env=env)
    sha=commit(tree,[head],'docs: preserve current '+path.name+' publication snapshot') if changes else head
    git('update-ref',ref,sha)
    return dict(original_head=head,snapshot=sha,changed_paths=changes,tree=tree)
live=snapshot(V,'refs/heads/development-history/live/main');audit=snapshot(A,'refs/heads/development-history/audit/master')
source_master=git('rev-parse','refs/heads/master',cwd='/opt/relion-opt-tools/testbed/src/relion');git('update-ref','refs/heads/development-history/source-master',source_master);git('update-ref','refs/heads/master',git('rev-parse','refs/remotes/upstream/master'))
assets=[]
for n in range(1,17):
    tag='relion-opt-v'+str(n);sha=git('rev-parse',tag+'^{}');p=pathlib.Path('/workspace/projects/relion-opt-releases')/(tag+'.tar.gz')
    record=dict(tag=tag,commit=sha,archive=str(p) if p.exists() else None)
    if p.exists():
        digest=hashlib.sha256(p.read_bytes()).hexdigest(); record.update(sha256=digest,bytes=p.stat().st_size)
        side=p.with_name(p.name+'.sha256')
        if side.exists():
            assert side.read_text().split()[0]==digest,(tag,'checksum mismatch')
        # Validate every regular archive file against the exact tagged blob.
        entries=git('ls-tree','-r',sha).splitlines();blobs={}
        for row in entries:
            meta,name=row.split('\t',1);blobs[name]=meta.split()[2]
        mismatches=[];count=0
        with tarfile.open(p,'r:gz') as tf:
            members=[m for m in tf.getmembers() if m.isfile()]
            for m in members:
                name=m.name.split('/',1)[1] if '/' in m.name else m.name
                payload=tf.extractfile(m).read();oid=git('hash-object','--stdin',data=payload)
                if blobs.get(name)!=oid:mismatches.append(name)
                count+=1
        record.update(archive_files=count,tag_blob_mismatches=mismatches)
        if mismatches: print('ARCHIVE MISMATCH',tag,mismatches,flush=True)
    assets.append(record)
manifest=dict(repository='genisvalentin/relion',upstream='3dem/relion',source_release='relion-opt-v16',source_commit=git('rev-parse','relion-opt-v16^{}'),live=live,audit=audit,source_master=source_master,upstream_master=git('rev-parse','refs/remotes/upstream/master'),assets=assets)
(BASE/'github-publication-manifest.json').write_text(json.dumps(manifest,indent=2))
readme='''# RELION optimization development archive\n\nThis is a fork of [3dem/relion](https://github.com/3dem/relion). The `relion-opt` default branch contains the unchanged **relion-opt-v16** source tree plus development documentation. See [README-opt.md](README-opt.md) for changes, qualification limits and build instructions.\n\n## Development records\n\n- [Development index](docs/development/00-Index.md), [roadmap](docs/development/02-Roadmap.md), [backlog](docs/development/04-Backlog.md), [results](docs/development/03-Results.md), [release ledger](docs/development/06-Releases.md).\n- [GitHub issues](https://github.com/genisvalentin/relion/issues?q=is%3Aissue) import the live issue records with their original IDs and current open/closed states. Historical metadata is retained; GitHub creation timestamps are import timestamps, not original development dates.\n- [GitHub releases](https://github.com/genisvalentin/relion/releases) correspond to the 16 original annotated release tags. Local tested source archives are attached where available; older releases have GitHub-generated source downloads. No draft artifact is promoted.\n- `docs/development` is the current Obsidian vault snapshot; `docs/audit` is the retired audit snapshot. Wikilinks are preserved verbatim. To browse with native links, open either directory as an Obsidian vault. GitHub issue/release bodies use ordinary web links.\n- Full independent vault Git histories are preserved on `development-history/live/main` and `development-history/audit/master`; publication snapshot commits preserve pending note edits without modifying the local worktrees.\n\n## Git history and provenance\n\nAll original source work-package/integration branches and release tag objects retain their commit IDs and authors. The fork's `master` remains real upstream history; the original local master is preserved as `development-history/source-master`. Recovered dangling commits and obsolete annotated tag objects are explicitly namespaced under `development-history/recovered/`; they are historical experiments, not accepted releases.\n\nThe historical branch named `upstream/master-c8a33f5` points to locally authored `9aa02d00`, a tree snapshot of upstream, **not** the authentic upstream commit `c8a33f56`. Its original name and commit are retained for historical fidelity; do not infer upstream ancestry from that name.\n\nNo source code was changed or newly benchmarked by publication. Previously reported results retain their original hardware, fixture and scientific-gate limitations. Credentials, raw cryo-EM datasets, maps, scratch directories and rebuildable builds are not publication artifacts. Fork Actions are disabled during this historical import.\n\nNew publication-only commits use the verified account name and GitHub noreply address; original commit identities have not been rewritten. The pending E1 note has an invalid live state value `[[Issues.base]]`; its GitHub state is mapped from the committed `backlog` value, with the source note preserved unchanged.\n\nSee [publication manifest](docs/github-publication-manifest.json) for exact source identities and archive checksums, and [migration mappings](docs/github-migration.json) once the import is complete.\n'''
with tempfile.TemporaryDirectory(prefix='relion-publish-index-') as d:
    env={'GIT_INDEX_FILE':d+'/index'};git('read-tree','relion-opt-v16^{}',env=env)
    git('read-tree','-i','--prefix=docs/development/',live['snapshot'],env=env)
    git('read-tree','-i','--prefix=docs/audit/',audit['snapshot'],env=env)
    for name,data in [('README-GitHub.md',readme.encode()),('docs/github-publication-manifest.json',json.dumps(manifest,indent=2).encode())]:
        blob=git('hash-object','-w','--stdin',data=data);git('update-index','--add','--cacheinfo','100644',blob,name,env=env)
    tree=git('write-tree',env=env)
sha=commit(tree,[manifest['source_commit'],live['snapshot'],audit['snapshot']],'docs: publish complete RELION development history alongside v16')
git('update-ref','refs/heads/relion-opt',sha)
print(json.dumps({'publication_commit':sha,'live':live,'audit':audit,'assets':assets},indent=2))
