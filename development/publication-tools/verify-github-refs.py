import collections,json,pathlib,subprocess
BASE=pathlib.Path('/workspace/projects/RELION-opt');R=str(BASE/'github-publication.git');S='/opt/relion-opt-tools/testbed/src/relion'
def git(path,*args):return subprocess.check_output(['git','-C',path,*args],text=True).strip()
local={row.split()[1]:row.split()[0] for row in git(R,'for-each-ref','--format=%(objectname) %(refname)','refs/heads','refs/tags').splitlines()}
remote={row.split()[1]:row.split()[0] for row in git(R,'ls-remote','--refs','github').splitlines()}
missing={k:v for k,v in local.items() if remote.get(k)!=v};assert not missing,missing
source={row.split()[1]:row.split()[0] for row in git(S,'for-each-ref','--format=%(objectname) %(refname)','refs/heads','refs/tags').splitlines()}
for ref,sha in source.items():
    target='refs/heads/development-history/source-master' if ref=='refs/heads/master' else ref
    assert remote[target]==sha,(ref,target)
upstream=git(R,'ls-remote','git@github.com:3dem/relion.git','refs/heads/master').split()[0];assert remote['refs/heads/master']==upstream
# Verify every original released tree entry, excluding only new publication documentation.
old=git(R,'ls-tree','-r','relion-opt-v16^{}');new=git(R,'ls-tree','-r','relion-opt');old_entries={line.split('\t',1)[1]:line.split('\t',1)[0] for line in old.splitlines()};new_entries={line.split('\t',1)[1]:line.split('\t',1)[0] for line in new.splitlines()};assert all(new_entries.get(p)==meta for p,meta in old_entries.items() if p!='README.md')
recovered=json.loads((BASE/'github-recovered-history.json').read_text());kinds=collections.Counter(x['kind'] for xs in recovered.values() for x in xs)
report=dict(local_published_branches=sum(k.startswith('refs/heads/') for k in local),local_published_tags=sum(k.startswith('refs/tags/') for k in local),remote_total_branches=sum(k.startswith('refs/heads/') for k in remote),remote_total_tags=sum(k.startswith('refs/tags/') for k in remote),source_branches=sum(k.startswith('refs/heads/') for k in source),source_tags=sum(k.startswith('refs/tags/') for k in source),recovered=dict(kinds),all_source_refs_exact=True,all_staging_refs_exact=True,upstream_master_unchanged=upstream,release_source_tree_entries_unchanged=len(old_entries)-1,documentation_exceptions=['README.md: fork navigation banner'],publication_commit=remote['refs/heads/relion-opt'],source_commits=int(git(S,'rev-list','--all','--count')),publication_commits=int(git(R,'rev-list','--branches','--tags','--count')))
(BASE/'github-ref-verification.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))
