import argparse, concurrent.futures as cf, hashlib, json, random, re, shutil, struct, subprocess, sys
from collections import Counter, defaultdict
from pathlib import Path
root=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(root/'tools'))
from starfile_np import read_star
base='https://ftp.empiar.pdbj.org/archive/'

def digest(p):
    with p.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()

def fetch(url,dst,first,last):
    if dst.is_file() and dst.stat().st_size==last-first+1: return
    tmp=dst.with_suffix(dst.suffix+'.part'); hdr=dst.with_suffix(dst.suffix+'.headers')
    subprocess.run(['curl','-fLsS','--connect-timeout','12','--max-time','180','--retry','2','--max-filesize',str(last-first+1),'-H','Accept-Encoding: identity','--range',f'{first}-{last}','-D',str(hdr),'-o',str(tmp),url+f'?relion_range={first}-{last}'],check=True)
    assert re.findall(r'^Content-Range: bytes ([0-9]+)-([0-9]+)/([0-9]+)',hdr.read_text(),re.M|re.I)[-1][:2]==(str(first),str(last)),hdr
    assert tmp.stat().st_size==last-first+1,tmp
    tmp.replace(dst)

def header(url,path,box):
    fetch(url,path,0,1023); b=path.read_bytes(); x,y,n,mode=struct.unpack_from('<4i',b); e=struct.unpack_from('<i',b,92)[0]
    assert b[208:212]==b'MAP ' and (x,y,mode,e)==(box,box,2,0) and n>0,(path,x,y,mode,e)
    return bytearray(b),n

def prep(id,pilot,plan_only):
    orig=root/'datasets'/('EMPIAR-'+id); d=orig/'30k'; raw=orig/('shiny_2sets.star' if id=='10028' else 'original_run-data.star'); loop=read_star(raw).blocks[0].first_loop; cols=loop.columns; ic=cols.index('_rlnImageName'); by=defaultdict(dict)
    excluded=[]
    if id=='10028':
        data=[]; bad=set()
        for lineno,line in enumerate(raw.open(),1):
            if '@' not in line:continue
            row=line.split()
            if len(row)!=len(cols):
                assert len(row)==len(cols)+1 and re.fullmatch(r'[0-9]+@Particles/MRC_(0601|1901)/[0-9]+_particles_shiny_nb50_new\.mrcs',row[ic]),(lineno,row)
                bad.add(row[ic].split('@')[1]); excluded.append(dict(line=lineno,stack=row[ic].split('@')[1]))
            else:data.append(row)
        assert len(data)+len(excluded)==105247 and len(excluded)==1,excluded
        data=[r for r in data if r[ic].split('@')[1] not in bad]
    else:data=loop.rows()
    for r in data:
        i,path=r[ic].split('@'); i=int(i); assert i>0 and i not in by[path]; by[path][i]=list(r)
    box=360 if id=='10028' else 256; stride=4*box*box
    cache=d/'ranges'; d.mkdir(exist_ok=True); cache.mkdir(exist_ok=True)
    prior=json.loads((orig/'subset-manifest.json').read_text()); assert prior['id']==id and prior['images']==10000 and prior['source_star_sha256']==digest(raw)
    tasks=[]; seen=defaultdict(set)
    for entry in prior['sources']:
        path=entry['url'].split('/data/',1)[1].removeprefix('Particle-Stack/'); a,z=entry['source_indices']; ids=list(range(a,z+1)); assert set(ids)<=by[path].keys() and not seen[path].intersection(ids)
        tasks.append((path,ids));seen[path].update(ids)
    assert sum(map(len,seen.values()))==10000
    left=20000
    if id=='10028':
        names=sorted(by); random.Random(10028).shuffle(names)
        for name in names:
            assert re.fullmatch(r'Particles/MRC_(0601|1901)/[0-9]+_particles_shiny_nb50_new\.mrcs',name),name
            ids=sorted(by[name].keys()-seen[name])[:left]
            if not ids: continue
            assert ids==list(range(ids[0],ids[-1]+1)),name
            tasks.append((name,ids));left-=len(ids)
            if not left:break
    else:
        assert len(by)==1; name,rows=next(iter(by.items())); assert set(rows)==set(range(1,130001))
        rng=random.Random(30097)
        for j in range(100):
            taken=set(seen[name]); candidates=list(range(j*1300+1,j*1300+1202)); rng.shuffle(candidates)
            for _ in range(2):
                start=next(i for i in candidates if not taken.intersection(range(i,i+100)))
                ids=list(range(start,start+100)); tasks.append((name,ids));taken.update(ids);left-=100
    assert left==0 and sum(len(v) for _,v in tasks)==30000 and len({(k,i) for k,v in tasks for i in v})==30000
    if id=='10097':
        c=Counter(by[k][i][cols.index('_rlnRandomSubset')] for k,v in tasks for i in v); assert all(13000<=c[str(h)]<=17000 for h in (1,2)),c
        print('Planned deposited halves',dict(c),flush=True)
    print(id,'plan',len(tasks),'ranges; existing bytes',10000*stride,'new bytes',20000*stride,flush=True)
    if plan_only:return
    for name in ('reference.sha256','source-ref.gz','source-ref.mrc','reference.mrc','mask.mrc'):
        if not (d/name).exists(): (d/name).symlink_to('../'+name)
    jobs=list(enumerate(tasks))
    if pilot: jobs=[jobs[0],jobs[len(prior['sources'])]]
    rows=[]; blobs=[]; sources=[]
    def get(job):
        j,(src,ids)=job; url=base+id+'/data/'+('' if id=='10028' else 'Particle-Stack/')+src
        a=1024+(ids[0]-1)*stride; z=1024+ids[-1]*stride-1
        if j<len(prior['sources']):
            cached=orig/'ranges'; f=cached/f'{j:04d}.bin'; h,n=header(url,cached/f'{j:04d}.mrc-head',box); e=prior['sources'][j]
            assert url==e['url'] and [a,z]==e['range'] and digest(f)==e['sha256'] and f.stat().st_size==z-a+1
        else:
            h,n=header(url,cache/f'{j:04d}.mrc-head',box); f=cache/f'{j:04d}.bin'; fetch(url,f,a,z)
        assert ids[-1]<=n
        print(id,j,src,ids[0],ids[-1],f.stat().st_size,flush=True)
        return h,f,dict(url=url,source_indices=[ids[0],ids[-1]],range=[a,z],sha256=digest(f))
    with cf.ThreadPoolExecutor(6) as pool:
        for (_, (path,ids)),(h,f,src) in zip(jobs,pool.map(get,jobs)):
            blobs.append(f);sources.append(src)
            for i in ids:
                r=by[path][i].copy(); r[ic]=f'{len(rows)+1:06d}@subset.mrcs';rows.append(r)
    if pilot:return
    assert len(rows)==30000
    halves=None
    if id=='10097':
        halves=Counter(r[cols.index('_rlnRandomSubset')] for r in rows);assert set(halves)=={'1','2'} and min(halves.values())>=13000,halves
    # MRCS: one section per image; calibrate pixel size and retain native x/y.
    px=1.34 if id=='10028' else 1.31
    struct.pack_into('<i',h,8,len(rows)); struct.pack_into('<3i',h,28,box,box,1);struct.pack_into('<3f',h,40,box*px,box*px,px);struct.pack_into('<3f',h,52,90.,90.,90.);struct.pack_into('<3i',h,64,1,2,3);struct.pack_into('<i',h,88,0)
    with (d/'subset.mrcs.part').open('wb') as out:
        out.write(h)
        for f in blobs:
            with f.open('rb') as src:shutil.copyfileobj(src,out,2**20)
    (d/'subset.mrcs.part').replace(d/'subset.mrcs')
    assert (d/'subset.mrcs').stat().st_size==1024+stride*len(rows)
    (d/'subset_legacy.star').write_text('data_images\n\nloop_\n'+''.join(f'{c} #{i}\n' for i,c in enumerate(cols,1))+''.join(' '.join(r)+'\n' for r in rows))
    (d/'subset-manifest.json').write_text(json.dumps(dict(id=id,seed=int(id),parent_subset_manifest_sha256=digest(orig/'subset-manifest.json'),reused_parent_images=10000,new_image_bytes=20000*stride,box=box,images=len(rows),deposited_halves=halves,excluded_malformed_sources=excluded,source_star_sha256=digest(raw),stack_sha256=digest(d/'subset.mrcs'),image_bytes=stride*len(rows),sources=sources),indent=2)+'\n')
    print(id,'assembled',len(rows),'halves',halves,flush=True)

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('id',choices=('10028','10097'));p.add_argument('--pilot',action='store_true');p.add_argument('--plan',action='store_true');o=p.parse_args();prep(o.id,o.pilot,o.plan)
