import sys,numpy as np
exec(open('sim_atomics.py').read().split("contrib = (cells")[0].replace("print(f'img","pass #"))
def corners(c): return np.stack([c,c+1,c+mx,c+mx+1,c+mx*my,c+mx*my+1,c+mx*my+mx,c+mx*my+mx+1],-1)
pix=np.arange(np_)
for S in (8,16,24,32,48):
    keys=np.full((np_,S),-1,np.int64); fl=0
    for k in range(len(ori)):
        c=cells[k]; act=c>=0
        if not act.any(): continue
        cs=corners(np.where(act,c,0))
        for j in range(8):
            v=cs[:,j]; slot=((v*2654435761)&0xffffffff)%S
            cur=keys[pix,slot]
            miss=act&(cur!=v)
            fl+=int((miss&(cur>=0)).sum())
            keys[pix[miss],slot[miss]]=v[miss]
    fl+=int((keys>=0).sum())
    print(f'direct-mapped per-thread voxel cache S={S}: global atomics {3*fl:,}')
