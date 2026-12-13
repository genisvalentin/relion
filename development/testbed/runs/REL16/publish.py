#!/usr/bin/env python3
"""Publish only the exact passing v16 archive; verify tag/artifact before cleanup."""
import hashlib,json,pathlib,shutil,subprocess
T=pathlib.Path('/opt/relion-opt-tools/testbed');S=T/'src/wt/REL16';R=T/'runs/REL16/stage'
SHA='8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc';name='relion-opt-v16';tag=name
assert (R/'verified.txt').read_text().strip()==f'V16_SOURCE_STAGE_PASS {SHA}'
assert 'V16_CLASSIFICATION_PASS' in (R/'classification.out').read_text()
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=S,text=True).strip()==SHA
assert not subprocess.check_output(['git','status','--porcelain'],cwd=S,text=True).strip()
assert subprocess.run(['git','rev-parse','--verify',f'refs/tags/{tag}'],cwd=S,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode!=0
archive=R/(name+'.tar.gz');expected=(R/'artifact.sha256').read_text().split()[0]
def digest(p):
    h=hashlib.sha256()
    with p.open('rb') as f:
        for b in iter(lambda:f.read(1<<20),b''):h.update(b)
    return h.hexdigest()
assert digest(archive)==expected
subprocess.run(['gzip','-t',str(archive)],check=True)
subprocess.run(['sha256sum','-c','executables.sha256'],cwd=R/'install',check=True)
dest=pathlib.Path('/workspace/projects/relion-opt-releases')/archive.name
assert not dest.exists();assert not pathlib.Path(str(dest)+'.sha256').exists()
shutil.copy2(archive,dest);assert digest(dest)==expected
pathlib.Path(str(dest)+'.sha256').write_text(f'{expected}  {dest.name}\n')
subprocess.run(['sha256sum','-c',dest.name+'.sha256'],cwd=dest.parent,check=True)
subprocess.run(['git','tag','-a',tag,SHA,'-m','relion-opt v16: I95 CUDA no-alignment 3D classification and capacity-aware projector admission; source archive/default/rollback gates PASS'],cwd=S,check=True)
peeled=subprocess.check_output(['git','rev-parse',tag+'^{}'],cwd=S,text=True).strip();assert peeled==SHA
assert subprocess.check_output(['git','cat-file','-t',tag],cwd=S,text=True).strip()=='tag'
# Preserve compiler and build/installed binary identity receipts before deleting rebuildable trees.
with (R/'build.executables.sha256').open('w') as f:
    subprocess.run(['sha256sum','bin/relion_refine','bin/relion_refine_mpi'],cwd=R/'build',stdout=f,check=True)
shutil.copy2(R/'build/CMakeCache.txt',R/'CMakeCache.verified.txt')
F=R/'verified-flags';F.mkdir()
for p in (R/'build/src/apps/CMakeFiles').glob('*/flags.make'):
    if p.parent.name in ('refine.dir','refine_mpi.dir','relion_gpu_util.dir'):
        shutil.copy2(p,F/(p.parent.name+'.flags.make'))
receipt={'tag':tag,'peeled_sha':peeled,'artifact':str(dest),'sha256':expected,'archive_bytes':dest.stat().st_size,'verified_stage':str(R/'verified.txt'),'installed_prefix':str(R/'install'),'source_worktree':str(S)}
(R/'release.json').write_text(json.dumps(receipt,indent=2)+'\n');print(json.dumps(receipt,indent=2),flush=True)
# Tests have exited; keep installed suite, receipts, staged/delivered archives and sources.
removed=[]
for p in [R/'build',R/'export']:
    assert p.is_dir() and not p.is_symlink();removed.append(str(p));shutil.rmtree(p)
(R/'cleanup.json').write_text(json.dumps({'removed_rebuildable_trees':removed,'preserved':['install','source worktree','source archive','logs/gates/reports']},indent=2)+'\n')
subprocess.run(['python3',str(T/'tools/clean_runs.py'),'--apply',str(R/'bg'),str(R/'mbsmoke'),str(R/'classification')],check=True)
subprocess.run(['sha256sum','-c','executables.sha256'],cwd=R/'install',check=True)
assert digest(dest)==expected
print('V16_RELEASE_PUBLISHED_AND_VERIFIED',flush=True)
