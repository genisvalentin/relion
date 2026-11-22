# Cost model for "subset first, add particles later" in auto-refine (GMAC per particle; model, not measurement)
import math
def hp(s): return int(math.pi*(s/2)**2/2)
# per-iteration per-particle costs from _cost_model.py regimes: (coarse GMAC, current box, significant samples)
reg={'o2':(0.08,70,1000),'o3':(2.70,114,500),'o4':(0.19,172,300),'o5':(0.77,236,300),'fin':(0.77,360,300)}
def cost(r, coarse_speed=1, fine_speed=1):
    c,cur,sig=reg[r]; fine=sig*32*hp(cur)/1e9
    return c/coarse_speed + 3*fine/fine_speed      # fine diff2 + wavg + BP ~ 3x fine diff2
sched=[('o2',4),('o3',4),('o4',3),('o5',4),('fin',1)]
def run(cs,fs,f_sub,catchup_frac_o3=0.05):
    base=sum(n*cost(r,cs,fs) for r,n in sched)
    sub=sum(n*cost(r,cs,fs)*(f_sub if r in('o2','o3') else 1) for r,n in sched)
    # newcomers (1-f) catch-up once: full order-2 coarse + order-3 coarse on top 5% orientations + sharp fine (100 sig) at o3 box
    c2=reg['o2'][0]/cs; c3=reg['o3'][0]*catchup_frac_o3/cs; f3=3*100*32*hp(114)/1e9/fs
    sub+= (1-f_sub)*(c2+c3+f3)
    return base,sub
for label,cs,fs in (('current kernels',1,1),('after A+C3 (coarse x20, fine x4)',20,4)):
    for f in (0.05,0.1,0.2):
        b,s=run(cs,fs,f); print(f"{label:34s} subset {f:.2f}: baseline {b:6.2f}  with subsets {s:6.2f}  E-step gain x{b/s:.2f}")
# share of global phase in baseline
for label,cs,fs in (('current',1,1),('after A+C3',20,4)):
    g=sum(n*cost(r,cs,fs) for r,n in sched if r in('o2','o3')); t=sum(n*cost(r,cs,fs) for r,n in sched); print(label,'global-phase share',round(g/t,2))
# FSC/resolution vs particle number (Rosenthal-Henderson: 1/d^2 = (2/B) ln N + c)
for B in (60,100,150):
    for N1,N2 in ((10000,1000000),(50000,1000000)):
        print(f"B={B}: going {N1}->{N2} particles raises 1/d^2 by {2/B*math.log(N2/N1):.3f} A^-2; at final d=3.0A the subset d={1/math.sqrt(max(1e-9,1/9-2/B*math.log(N2/N1))):.2f}A" if 1/9-2/B*math.log(N2/N1)>0 else f"B={B}: {N1}->{N2}: subset already at final resolution limit (curve saturated)")
