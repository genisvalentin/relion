import re,sys
T='/opt/relion-opt-tools/testbed/runs'
for name,log in [('BG',f'{T}/D0/traj-bg-head-1/run.log'),('HA',f'{T}/D0/traj-ha50k-head-1/run.log'),('RIB',f'{T}/EMPIAR-10028/baseline-30k-r1/refine.log')]:
    s=open(log).read()
    blocks=re.findall(r'Auto-refine: Iteration= (\d+).*?Resolution= ([\d.]+) \(no gain for (\d+) iter\).*?Changes in angles= ([\d.]+) degrees; and in offsets= ([\d.]+) Angstroms \(no gain for (\d+) iter\).*?Angular step= ([\d.]+) degrees; local searches= (\w+)',s,re.S)
    print(f'## {name}\n\n| update evaluated | step in force | resol counter | hidden counter | outcome | binding |\n|---|---|---|---|---|---|')
    prev=None
    for k,(it,res,nr,a,o,nh,step,loc) in enumerate(blocks):
        it=int(it); nr=int(nr); nh=int(nh); step=float(step)
        nxt=float(blocks[k+1][6]) if k+1<len(blocks) else None
        adv = (prev is not None and step<prev)
        binding = '' 
        if prev is not None:
            if adv: binding='advanced'
            else:
                miss=[]
                if nr<1: miss.append('resolution')
                if nh<1: miss.append('hidden')
                binding='held by '+' + '.join(miss) if miss else 'held (other)'
        print(f'| {it-1} | {step:g}° {"L" if loc=="true" else "G"} | {nr} | {nh} | {"step-down to "+format(step,"g") if adv else ""} | {binding} |')
        prev=step
    print()
