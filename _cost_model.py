import math
L=360; px=1.05; D=300.0; T_glob=81
def half_pix(size):
    r=size/2; return int(math.pi*r*r/2)
sched=[(2,'global',15.0),(3,'global',8.0),(4,'local',5.0),(5,'local',3.5),(5,'final',None)]
print("ord mode    coarse cur      O    T     Nc     Nf  coarseGMAC sig  fineGMAC")
for order,mode,res in sched:
    ang=360/(6*2**order); dirs=12*4**order; psi=6*2**order
    crs=ang/360*math.pi*D/1.2; coarse=2*math.ceil(px*L/crs)
    cur = L if res is None else min(L,2*(round(L*px/res)+10))
    coarse=min(coarse,cur)
    if mode=='global': O=dirs*psi; T=T_glob
    else:
        r=3*2*ang; frac=(1-math.cos(math.radians(r)))/2
        O=int(dirs*frac*min(psi,2*r/ang+1)); T=37
    Nc=half_pix(coarse); Nf=half_pix(cur)
    for sig in (100,1000):
        print("%d %-7s %5d %4d %7d %4d %6d %6d %9.2f %5d %8.2f"%(order,mode,coarse,cur,O,T,Nc,Nf,O*T*Nc/1e9,sig,sig*32*Nf/1e9))
for order,cs in ((2,24),(3,48),(4,94)):
    O=12*4**order*6*2**order; print('FP16 projection library order',order,O,'orient,', round(O*half_pix(cs)*4/1e9,3),'GB/class')
print('cross-term abs error (log-lik units) for FP16/BF16/FP8 vs whitened signal energy E_s')
for Es in (100,1000,10000):
    print(' E_s',Es,[round(u*math.sqrt(2)*math.sqrt(Es),3) for u in (2**-11,2**-8,2**-4)])
for bits,clip in ((8,6),(6,5),(4,4)):
    d=2*clip/2**bits; print(bits,'bit quantization, clip +-%d sigma: added noise var fraction'%clip, round(d*d/12,5))
base={'coarse':.25,'fine':.25,'weights_sync':.10,'wavg_bp':.20,'cpu_prep_io':.10,'mstep_mpi':.10}
opt={'coarse':(10,30),'fine':(3,6),'weights_sync':(3,5),'wavg_bp':(2,4),'cpu_prep_io':(5,10),'mstep_mpi':(2,4)}
for k,name in ((0,'conservative'),(1,'optimistic')):
    t=sum(base[x]/opt[x][k] for x in base)
    print(name,'compute-only speedup', round(1/t,1), {x:round(base[x]/opt[x][k]/t*100) for x in base},'% of new time')
    for alg in (1.5,2.5): print('   x algorithmic (Tier-2/3) factor',alg,'->',round(alg/t,1))
