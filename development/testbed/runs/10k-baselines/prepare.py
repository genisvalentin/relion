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

def prep(id,pilot):
    d=root/'datasets'/('EMPIAR-'+id); raw=d/('shiny_2sets.star' if id=='10028' else 'original_run-data.star'); loop=read_star(raw).blocks[0].first_loop; cols=loop.columns; ic=cols.index('_rlnImageName'); by=defaultdict(dict)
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
    box=360 if id=='10028' else 256; stride=4*box*box; cache=d/'ranges'; cache.mkdir(exist_ok=True); tasks=[]
    if id=='10028':
        assert sum(map(len,by.values()))==len(data)
        names=sorted(by); random.Random(10028).shuffle(names); left=10000
        for name in names:
            assert re.fullmatch(r'Particles/MRC_(0601|1901)/[0-9]+_particles_shiny_nb50_new\.mrcs',name),name
            ids=sorted(by[name]); n=min(left,len(ids)); ids=ids[:n]; assert ids==list(range(ids[0],ids[-1]+1)),name
            tasks.append((name,ids));left-=n
            if not left:break
    else:
        assert len(by)==1; name,rows=next(iter(by.items())); assert name=='T40_HA_130K-Equalized-Particle-Stack.mrcs'; assert set(rows)==set(range(1,130001))
        rng=random.Random(10097)
        for j in range(100):
            s=j*1300+rng.randint(1,1201);tasks.append((name,list(range(s,s+100))))
    if pilot:tasks=tasks[:1]
    rows=[]; blobs=[]; sources=[]
    def get(job):
        j,(src,ids)=job; url=base+id+'/data/'+('' if id=='10028' else 'Particle-Stack/')+src
        h,n=header(url,cache/f'{j:04d}.mrc-head',box); assert ids[-1]<=n
        a=1024+(ids[0]-1)*stride; z=1024+ids[-1]*stride-1; f=cache/f'{j:04d}.bin';fetch(url,f,a,z)
        print(id,j,src,ids[0],ids[-1],f.stat().st_size,flush=True)
        return h,f,dict(url=url,source_indices=[ids[0],ids[-1]],range=[a,z],sha256=digest(f))
    with cf.ThreadPoolExecutor(6) as pool:
        for (path,ids),(h,f,src) in zip(tasks,pool.map(get,enumerate(tasks))):
            blobs.append(f);sources.append(src)
            for i in ids:
                r=by[path][i].copy(); r[ic]=f'{len(rows)+1:06d}@subset.mrcs';rows.append(r)
    if pilot:return
    assert len(rows)==10000
    halves=None
    if id=='10097':
        halves=Counter(r[cols.index('_rlnRandomSubset')] for r in rows);assert set(halves)=={'1','2'} and min(halves.values())>4000,halves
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
    (d/'subset-manifest.json').write_text(json.dumps(dict(id=id,seed=int(id),box=box,images=len(rows),deposited_halves=halves,excluded_malformed_sources=excluded,source_star_sha256=digest(raw),stack_sha256=digest(d/'subset.mrcs'),image_bytes=stride*len(rows),sources=sources),indent=2)+'\n')
    print(id,'assembled',len(rows),'halves',halves,flush=True)

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('id',choices=('10028','10097'));p.add_argument('--pilot',action='store_true');o=p.parse_args();prep(o.id,o.pilot)
