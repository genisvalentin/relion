import sys,numpy as np
exec(open('sim_atomics.py').read().split("contrib = (cells")[0].replace("print(f'img","pass #"))
C=cells.reshape(len(ori),img_y,img_x)
def corners(c): return np.stack([c,c+1,c+mx,c+mx+1,c+mx*my,c+mx*my+1,c+mx*my+mx,c+mx*my+mx+1],-1)
for tw,th in ((8,8),(16,8),(8,4)):
    d=[]
    for r0 in range(0,img_y,th):
        for c0 in range(0,img_x,tw):
            s=C[:,r0:r0+th,c0:c0+tw].ravel(); s=s[s>=0]
            if len(s): d.append(len(np.unique(corners(s).ravel())))
    d=np.array(d); print(f'tile {tw}x{th}: tiles {len(d)} distinct voxels mean {d.mean():.0f} p50 {np.median(d):.0f} p90 {np.percentile(d,90):.0f} max {d.max()} sum*3 {3*d.sum():,}')
