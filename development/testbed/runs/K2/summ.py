import sys, statistics as st, collections
rows=[l.split() for l in open(sys.argv[1]) if l.strip()]
d=collections.defaultdict(list); bad=0
for r in rows:
    R,cfg,i,load,E,M,W,rc=r
    if float(load)>=6 or rc!='0': bad+=1; continue
    d[(R,cfg)].append((float(E),float(M),float(W)))
print('excluded runs (load>=6 or rc!=0):',bad)
def q(v):
    v=sorted(v); n=len(v)
    import numpy as np; return np.median(v), np.percentile(v,75)-np.percentile(v,25)
for R in ['L5','L4','G3']:
    base=None
    for cfg in ['int','k2','k2orig']:
        v=d.get((R,cfg));
        if not v: continue
        E=[x[0] for x in v]; M=[x[1] for x in v]; W=[x[2] for x in v]
        mE,iE=q(E); mW,_=q(W); mM,_=q(M)
        if cfg=='int': base=mE
        print('%s %-7s n=%d  E med %.3f s (IQR %.3f)  vs int %+.1f%%   M med %.3f  wall med %.2f  E=%s'%(R,cfg,len(v),mE,iE,100*(mE/base-1),mM,mW,E))
