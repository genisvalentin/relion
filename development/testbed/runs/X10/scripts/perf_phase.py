import sys, subprocess, collections, bisect
PERF='/opt/relion-opt-tools/perf/bin/perf'
f=sys.argv[1]
out=subprocess.run([PERF,'script','-i',f,'-F','tid,time,ip,sym,dso'],capture_output=True,text=True).stdout.splitlines()
rows=[]
for l in out:
    p=l.split(None,3)
    if len(p)<3: continue
    tid=int(p[0]); t=float(p[1].rstrip(':')); rest=p[3] if len(p)>3 else ''
    # rest: "SYM (DSO)"
    sym=rest.rsplit(' (',1)[0].strip(); dso=rest.rsplit(' (',1)[1].rstrip(')') if ' (' in rest else ''
    rows.append((tid,t,sym,dso))
tids=collections.Counter(r[0] for r in rows); main=min(tids)  # main thread = lowest tid (pid)
workers=[t for t in tids if t!=main and tids[t]>1000]
wt=sorted(r[1] for r in rows if r[0] in workers)
def near_worker(t,w=0.02):
    i=bisect.bisect_left(wt,t-w); return i<len(wt) and wt[i]<=t+w
ser=collections.Counter(); serd=collections.Counter(); loop=collections.Counter(); nser=nloop=0
def key(sym,dso):
    if dso.startswith('/usr/lib') or 'lib' in dso: 
        d=dso.split('/')[-1]
        if '[unknown]' in sym or sym.startswith('0x'): return d
        return d+':'+sym[:60]
    if dso in ('[unknown]','') : return 'kernel/unknown'
    return sym[:90]
for tid,t,sym,dso in rows:
    if tid==main and not near_worker(t): ser[key(sym,dso)]+=1; nser+=1
    else: loop[key(sym,dso)]+=1; nloop+=1
hz=999.0
print(f"file {f}: main tid {main}, workers {workers}; samples serial(main, no worker within 20ms) {nser} (~{nser/hz:.1f} s), loop {nloop} (~{nloop/hz:.1f} thread-s)")
print("--- top serial (main thread) ---")
for k,v in ser.most_common(30): print(f"{v/hz:7.2f} s {100*v/nser:5.1f}%  {k}")
print("--- top particle-loop (all threads) ---")
for k,v in loop.most_common(25): print(f"{v/hz:7.2f} s {100*v/nloop:5.1f}%  {k}")
