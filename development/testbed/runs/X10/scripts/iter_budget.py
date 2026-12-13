import re,sys,os,glob,json
def parse(run):
    log=open(os.path.join(run,'run.log'),errors='replace').read()
    blocks=re.split(r' Expectation iteration (\d+)',log)
    out=[]
    for i in range(1,len(blocks),2):
        it=int(blocks[i]); body=blocks[i+1]
        d={'it':it}
        for k in ['expectation','expectation_1','expectation_6','maximization','reconstruction','flatten solvent','iterate:  writeOutput','RcT1_BPrefRecon','RcT3_maxiOthers','RcT8_initials','mpiWaitEndOfExpectation','expectationSomeParticles']:
            m=re.search(r'^'+re.escape(k)+r'\s*:\s*([0-9.]+) sec',body,re.M)
            d[k]=float(m.group(1)) if m else None
        out.append(d)
    # walls from optimiser mtimes
    rd=os.path.join(run,'run')
    files=sorted(glob.glob(os.path.join(rd,'run_it*_optimiser.star')))
    mt={int(re.search(r'run_it(\d+)_',f).group(1)):os.path.getmtime(f) for f in files}
    fin=os.path.join(rd,'run_optimiser.star')
    for d in out:
        it=d['it']
        d['wall']=mt[it]-mt[it-1] if it in mt and it-1 in mt else None
    final=os.path.getmtime(fin)-mt[max(mt)] if os.path.exists(fin) else None
    return out,final,mt
for run in sys.argv[1:]:
    out,final,mt=parse(run)
    print('##',run)
    print('it  wall   E      E6     M     recon  maxiOth write  other')
    tot={'wall':0,'E':0,'M':0,'W':0,'oth':0}
    for d in out:
        if d['wall'] is None: 
            print(d['it'],'(final joined, no table) E=',d['expectation']); continue
        oth=d['wall']-d['expectation']-d['maximization']-(d['iterate:  writeOutput'] or 0)
        f=lambda x: f"{x:6.2f}" if x is not None else "   -  "
        print(f"{d['it']:2d}",f(d['wall']),f(d['expectation']),f(d['expectation_6']),f(d['maximization']),f(d['reconstruction']),f(d['RcT3_maxiOthers']),f(d['iterate:  writeOutput']),f(oth))
        tot['wall']+=d['wall'];tot['E']+=d['expectation'];tot['M']+=d['maximization'];tot['W']+=d['iterate:  writeOutput'] or 0;tot['oth']+=oth
    print('sum iters', {k:round(v,1) for k,v in tot.items()}, 'final', round(final,1) if final else None)
