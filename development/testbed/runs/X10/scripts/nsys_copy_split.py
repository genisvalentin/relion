import sqlite3, sys, collections
def union(iv):
    iv=sorted(iv); u=0; cs=ce=None
    for a,b in iv:
        if cs is None: cs,ce=a,b
        elif a>ce: u+=ce-cs; cs,ce=a,b
        else: ce=max(ce,b)
    return u+(ce-cs if cs is not None else 0)
K=[];C=[];kinds=collections.Counter();kb=collections.Counter();kn=collections.Counter()
for f in sys.argv[1:]:
    c=sqlite3.connect(f)
    k=c.execute('select start,end from CUPTI_ACTIVITY_KIND_KERNEL').fetchall(); K+=k
    for s,e,kind,b in c.execute('select start,end,copyKind,bytes from CUPTI_ACTIVITY_KIND_MEMCPY'):
        C.append((s,e)); kinds[kind]+=(e-s)/1e9; kb[kind]+=b/1e9; kn[kind]+=1
    try: C+=c.execute('select start,end from CUPTI_ACTIVITY_KIND_MEMSET').fetchall()
    except: pass
    print(f, 'kernels', len(k), 'sum %.1f s'%(sum(e-s for s,e in k)/1e9), 'union %.1f s'%(union(k)/1e9))
print('ALL ranks: kernel union %.1f s, copy+memset union %.1f s, total union %.1f s'%(union(K)/1e9, union(C)/1e9, union(K+C)/1e9))
print('copy kinds (1=H2D,2=D2H,8=D2D,10=P2P): time s', {k:round(v,2) for k,v in kinds.items()}, 'GB', {k:round(v,2) for k,v in kb.items()}, 'n', dict(kn))
