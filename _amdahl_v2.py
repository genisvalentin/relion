# Revised Amdahl model after review round 6 (model, NOT measurement; replace shares with P0 profile)
profiles={
 'P-a E-step-heavy (M-step+MPI 10%)':{'coarse':.25,'fine':.25,'weights_sync':.10,'wavg_bp':.20,'prep_io':.10,'mstep_mpi':.10},
 'P-b M-step-heavy (M-step+MPI 30%)':{'coarse':.20,'fine':.18,'weights_sync':.07,'wavg_bp':.15,'prep_io':.10,'mstep_mpi':.30},
}
# stage speedups (conservative, optimistic) after review
sp={'coarse':(8,25),'fine':(3,6),'weights_sync':(3,5),'wavg_bp':(1.5,3),'prep_io':(5,10),'mstep_mpi':(3,10)}
estep=['coarse','fine','weights_sync','wavg_bp','prep_io']
for pname,sh in profiles.items():
  for k,lab in ((0,'cons'),(1,'opt')):
    t={s:sh[s]/sp[s][k] for s in sh}; tot=sum(t.values())
    base=1/tot
    # 28 subsets: E-step-only factor (1.3 cons, 1.6 opt) ; WP-SCHED fewer iterations (1.0, 1.15) on everything
    sub=(1.3,1.6)[k]; sch=(1.0,1.15)[k]
    tot2=sum(t[s]/(sub if s in estep else 1) for s in sh)
    print(f"{pname:36s} {lab}: compute-only x{base:4.1f} | +#28 x{1/tot2:4.1f} | +#28+SCHED x{sch/tot2:4.1f} | remaining shares: "+", ".join(f"{s} {t[s]/tot*100:.0f}%" for s in sh))
