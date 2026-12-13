#!/usr/bin/env python3
"""Create a memory-bounded 288-pixel copy of the same I62 particle identities and masks."""
from collections import Counter
import json
import os
from pathlib import Path
import struct
import subprocess
import sys

import numpy as np

from baseline import B, D, M, REF, T, h, particle_rows, roster

SRC = T / 'runs/I62/baseline-6k-r1/particles.star'
IMAGE = B / 'install/bin/relion_image_handler'
N = 288
OLD = 360
ANGPIX = 1.675


def header(path, cases):
    with path.open('rb') as f:
        raw=f.read(1024)
    nx,ny,nz,mode=struct.unpack_from('<4i',raw)
    assert (nx,ny,nz) == cases and mode == 2 and raw[208:212] == b'MAP ', (path,nx,ny,nz,mode)
    extra=struct.unpack_from('<i',raw,92)[0]
    assert extra >= 0 and path.stat().st_size == 1024+extra+nx*ny*nz*4
    return raw, 1024+extra


def mask_copy(source,dest):
    raw,offset=header(source,(OLD,OLD,OLD))
    x=np.memmap(source,'<f4',offset=offset,mode='r',shape=(OLD,)*3)
    hdr=bytearray(raw)
    struct.pack_into('<3i',hdr,0,N,N,N)
    struct.pack_into('<3i',hdr,28,N,N,N)
    struct.pack_into('<i',hdr,92,0)
    # Keep XYZ, starts, origin and the cell size exactly as in the source.
    row=np.arange(N)*(OLD/N)
    lo=np.floor(row).astype(int); hi=lo+1
    t=(row-lo).astype('float32')
    minimum=1.0; maximum=0.0; total=0.0; total2=0.0; soft=0; support=0
    with dest.open('xb') as f:
        f.write(hdr)
        for z,(k,l,a) in enumerate(zip(lo,hi,t)):
            zplane=(1-a)*x[k]+a*x[l]
            yplane=(1-t[:,None])*zplane[lo]+t[:,None]*zplane[hi]
            plane=(1-t[None,:])*yplane[:,lo]+t[None,:]*yplane[:,hi]
            assert np.isfinite(plane).all()
            minimum=min(minimum,float(plane.min())); maximum=max(maximum,float(plane.max()))
            total+=float(plane.sum(dtype='float64')); total2+=float(np.square(plane).sum(dtype='float64'))
            soft+=int(np.count_nonzero((plane>0)&(plane<1))); support+=int(np.count_nonzero(plane))
            f.write(plane.astype('<f4',copy=False).tobytes())
        assert minimum==0 and 0<maximum<=1 and soft and support,(source,minimum,maximum,soft,support)
        mean=total/N**3
        f.seek(76); f.write(struct.pack('<3f',minimum,maximum,mean))
        f.seek(216); f.write(struct.pack('<f',max(0,total2/N**3-mean**2)**.5))
    header(dest,(N,)*3)
    return {'source':str(source),'source_sha':h(source),'sha':h(dest),'nonzero':support,'soft':soft}


def main():
    require=[2,3]
    assert len(sys.argv) in require,'usage: prepare288.py OUTDIR [pilot]'
    out=Path(sys.argv[1]).resolve()
    assert out.parent == (T/'runs/I62').resolve()
    limit=12 if len(sys.argv)==3 and sys.argv[2]=='pilot' else 6000
    assert len(sys.argv)==2 or limit==12
    out.mkdir(exist_ok=False)
    pre, cols, orig = particle_rows(SRC)
    img=cols.index('_rlnImageName'); half=cols.index('_rlnRandomSubset')
    assert len(orig)==6000
    selected={k:[r for r in orig if r[half]==k][:limit//2] for k in ('1','2')}
    keep={r[img] for rows in selected.values() for r in rows}
    raw=[r for r in orig if r[img] in keep]
    assert len(raw)==limit
    staged=[]
    for r in raw:
        i,name=r[img].split('@',1)
        q=r.copy(); q[img]=f'{i}@{(D/name).resolve()}'; staged.append(q)
    (out/'stage.star').write_text('\n'.join(pre+[' '.join(r) for r in staged])+'\n')
    env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env['LD_LIBRARY_PATH']='/opt/cuda/current/lib64:'+env.get('LD_LIBRARY_PATH','')
    scale=['--angpix','1.34','--rescale_angpix',str(ANGPIX),'--force_header_angpix',str(ANGPIX),'--verb','0']
    def call(name,argv):
        (out/f'{name}.argv.json').write_text(json.dumps(argv,indent=2)+'\n')
        with (out/f'{name}.log').open('wb') as f:
            subprocess.run(argv,env=env,cwd=out,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=1200)
    call('resample-particles',[str(IMAGE),'--i','stage.star','--o','particles.mrcs',*scale])
    hdr,off=header(out/'particles.mrcs',(N,N,limit))
    stack=np.memmap(out/'particles.mrcs','<f4',mode='r',offset=off,shape=(limit,N,N))
    for j in range(0,limit,64):
        buf=stack[j:j+64]
        assert np.isfinite(buf).all() and np.all(np.std(buf,axis=(1,2),dtype='float64')>0)
    # Use original metadata bytes/tokens for poses, offsets, CTF and half labels.
    # The handler's stack-order STAR verifies the row-to-frame mapping before we write it.
    auto=out/'stage_particles.mrcs.star'
    _, c, transformed=particle_rows(auto)
    assert len(transformed)==limit
    for j,(old,new) in enumerate(zip(staged,transformed)):
        token=new[c.index('_rlnImageName')]; index,name=token.split('@',1)
        assert int(index)==j+1 and name=='particles.mrcs',token
        for key in ('_rlnRandomSubset','_rlnAngleRot','_rlnAngleTilt','_rlnAnglePsi','_rlnOriginXAngst','_rlnOriginYAngst','_rlnDefocusU','_rlnDefocusV'):
            assert abs(float(old[cols.index(key)])-float(new[c.index(key)]))<1.e-4,(key,old,new)
    optic_cols=[s.split()[0] for s in pre[pre.index('data_optics'):pre.index('data_particles')] if s.startswith('_')]
    first=pre.index('data_optics'); last=pre.index('data_particles')
    opts=[i for i in range(first,last) if len(pre[i].split())==len(optic_cols) and pre[i].split()[0]=='1']
    assert len(opts)==1
    opt=pre[opts[0]].split()
    opt[optic_cols.index('_rlnImageSize')]=str(N)
    opt[optic_cols.index('_rlnImagePixelSize')]=str(ANGPIX)
    pre[opts[0]]=' '.join(opt)
    rows=[]; mapping=[]
    for j,r in enumerate(raw,1):
        q=r.copy(); q[img]=f'{j:06d}@{out / "particles.mrcs"}'; rows.append(q)
        mapping.append([r[img],q[img],int(r[half])])
    (out/'particles.star').write_text('\n'.join(pre+[' '.join(r) for r in rows])+'\n')
    assert roster(out/'particles.star') == {q:z for _,q,z in mapping}
    # Absolute frame remains unchanged; output grid centres map to the same physical coordinates.
    call('resample-reference',[str(IMAGE),'--i',str(REF),'--o',str(out/'reference.mrc'),*scale])
    header(out/'reference.mrc',(N,)*3)
    mask_h=[]; stats={}
    for name in ('mask_lsu.mrc','mask_ssu_body.mrc','mask_ssu_head.mrc'):
        dst=out/name
        stats[name]=mask_copy(M/name,dst)
        hh,oo=header(dst,(N,)*3)
        mask_h.append(np.memmap(dst,'<f4',mode='r',offset=oo,shape=(N,)*3))
    overlap=[int(np.count_nonzero((mask_h[i]>0)&(mask_h[j]>0))) for i,j in ((0,1),(0,2),(1,2))]
    assert min(overlap)>0,overlap
    old_body=(M/'bodies.star').read_text()
    new_body=old_body.replace(str(M)+'/',str(out)+'/')
    assert new_body!=old_body and str(M) not in new_body
    (out/'bodies.star').write_text(new_body)
    pin=('particles.star','particles.mrcs','reference.mrc','bodies.star',*stats)
    (out/'inputs.sha256').write_text(''.join(f'{h(out/k)}  {k}\n' for k in pin))
    receipt=dict(source_star=str(SRC),source_sha=h(SRC),stack_original=str(D/'subset.mrcs'),reference_original=str(REF),
                 image_handler=str(IMAGE),image_handler_sha=h(IMAGE),box=N,angpix=ANGPIX,count=limit,half_counts=Counter(q[2] for q in mapping),
                 old_new_half=mapping,mask=stats,pair_intersections=overlap)
    (out/'fixture.json').write_text(json.dumps(receipt,indent=2)+'\n')
    print(f'I62_288_FIXTURE_PASS n={limit} overlap={overlap}',flush=True)


if __name__=='__main__':
    main()
