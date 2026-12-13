import argparse, json, random, struct, sys, shutil
from pathlib import Path
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
root=Path(__file__).resolve().parents[2]; sys.path[:0]=[str(root/'runs/10k-baselines'),str(root/'tools')]
from prepare import fetch,digest
from starfile_np import read_star
p=root/'datasets/EMPIAR-10097'; old=p/'30k'; out=p/'50k'; raw=p/'original_run-data.star'; B=4*256**2
m=json.loads((old/'subset-manifest.json').read_text()); assert m['images']==30000 and m['source_star_sha256']==digest(raw)
url=m['sources'][0]['url']; used=set()
for e in m['sources']:
    a,z=e['source_indices']; assert e['url']==url and not used.intersection(range(a,z+1));used.update(range(a,z+1))
assert len(used)==30000
r=random.Random(50097); plan=[]
for j in range(100):
    starts=list(range(j*1300+1,j*1300+1202)); r.shuffle(starts)
    for _ in range(2):
        a=next(a for a in starts if not used.intersection(range(a,a+100)));plan.append(a);used.update(range(a,a+100))
assert len(used)==50000
ap=argparse.ArgumentParser();ap.add_argument('--pilot',action='store_true');o=ap.parse_args()
cache=out/'ranges';cache.mkdir(parents=True,exist_ok=True)
def get(job):
    j,a=job; lo=1024+(a-1)*B;hi=lo+100*B-1; f=cache/f'{j:04d}.bin';fetch(url,f,lo,hi);print(j,a,f.stat().st_size,flush=True)
    return f,dict(url=url,source_indices=[a,a+99],range=[lo,hi],sha256=digest(f))
if o.pilot: get((0,plan[0])); raise SystemExit(0)
assert digest(old/'subset.mrcs')==m['stack_sha256']
oldtab=read_star(old/'subset_legacy.star').blocks[0].first_loop; tab=read_star(raw).blocks[0].first_loop;cols=tab.columns;assert cols==oldtab.columns
ic=cols.index('_rlnImageName');hc=cols.index('_rlnRandomSubset'); source={int(v[ic].split('@')[0]):v for v in tab.rows()};assert set(source)==set(range(1,130001))
rows=oldtab.rows(); assert len(rows)==30000
for a in plan:
    for i in range(a,a+100):
        row=source[i].copy();row[ic]=f'{len(rows)+1:06d}@subset.mrcs';rows.append(row)
assert len(rows)==50000 and len({x[ic] for x in rows})==50000
halves=Counter(x[hc] for x in rows);assert set(halves)=={'1','2'} and min(halves.values())>24000,halves
with ThreadPoolExecutor(6) as pool: files=list(pool.map(get,enumerate(plan)))
with (old/'subset.mrcs').open('rb') as f,(out/'subset.mrcs.part').open('wb') as g:
    h=bytearray(f.read(1024));assert h[208:212]==b'MAP ' and struct.unpack_from('<4i',h)==(256,256,30000,2);struct.pack_into('<i',h,8,50000);g.write(h);shutil.copyfileobj(f,g,2**20)
    for dst,_ in files:
        with dst.open('rb') as f:shutil.copyfileobj(f,g,2**20)
assert (out/'subset.mrcs.part').stat().st_size==1024+50000*B;(out/'subset.mrcs.part').replace(out/'subset.mrcs')
(out/'subset_legacy.star').write_text('data_images\n\nloop_\n'+''.join(f'{c} #{i}\n' for i,c in enumerate(cols,1))+''.join(' '.join(v)+'\n' for v in rows))
for n in ('reference.sha256','source-ref.gz','source-ref.mrc','reference.mrc','mask.mrc'):
    if not (out/n).exists():(out/n).symlink_to('../'+n)
(out/'subset-manifest.json').write_text(json.dumps(dict(id='10097',images=50000,seed=50097,new_image_bytes=20000*B,image_bytes=50000*B,reused_parent_images=30000,deposited_halves=halves,parent_subset_manifest_sha256=digest(old/'subset-manifest.json'),source_star_sha256=m['source_star_sha256'],stack_sha256=digest(out/'subset.mrcs'),sources=m['sources']+[v for _,v in files]),indent=2)+'\n')
print('verified 50000',halves,flush=True)
