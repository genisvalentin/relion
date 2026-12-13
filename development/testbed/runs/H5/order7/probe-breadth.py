#!/usr/bin/env python3
"""Screen exact H5 cost versus angular prior width. No production edits."""
import hashlib
from pathlib import Path
import json
import re
from statistics import median
import subprocess as sp
import sys
from concurrent.futures import ThreadPoolExecutor

H = Path(__file__).resolve().parent.parent
T = H.parents[1]
S = T/'src/wt/H5Order7'
SHA = 'c9ba5551c0455c9bfc77c78644af31d5f2ad9de4'
D = Path(sys.argv[1]).resolve()
D.mkdir()

def check():
    assert sp.check_output(['git','rev-parse','HEAD'],cwd=S,text=True).strip() == SHA
    assert not sp.check_output(['git','status','--porcelain'],cwd=S,text=True).strip()
    assert Path('/sys/class/power_supply/AC/online').read_text().strip()=='1'
    assert Path('/sys/devices/system/cpu/cpufreq/policy4/energy_performance_preference').read_text().strip()=='performance'

check()
code=(H/'selector.cpp').read_text()
def replace(old,new):
    global code
    assert code.count(old)==1, old
    code=code.replace(old,new)
replace('if (argc!=3) return 2;','if (argc!=4) return 2;')
replace('    qs.push_back({179.999,89.999,0.,61.});', '''    const double frac = std::stod(argv[3]);
    qs.resize(96);
    const double sigma = frac > 0 ? RAD2DEG(frac * PI/8 - cache->rmax - 1e-5)/3. : step;
    if (!(sigma > 0)) return 3;
    double keep = 0, visit = 0;
    for (auto& q : qs) {
        q.sigma = sigma;
        keep += blocks(*cache, q).size();
        if (!cache->block_tree.empty()) {
            Matrix1D<RFLOAT> dir;
            Euler_angles2direction(q.rot,q.tilt,dir);
            const double cutoff = std::cos(cache->rmax + DEG2RAD(3*q.sigma) + 1e-5)-1e-12;
            cache->block_tree.visit(XX(dir),YY(dir),ZZ(dir),cutoff,[&](size_t){++visit;});
        }
    }
    const double n = qs.size() * (cache->bx.size()/(1+cache->nsym));
    std::cout << "WIDTH " << sigma << ' ' << keep/n << ' ' << visit/n << '\\n';''')
replace('for(int cycle=0;cycle<16;++cycle) for(size_t i=0;i<256;++i) {','for(int cycle=0;cycle<12;++cycle) for(size_t i=0;i<qs.size();++i) {')
replace('ms(now)*1000./4096.','ms(now)*1000./(12*qs.size())')
argv3=D/'selector.cpp'
argv3.write_text(code)
sources=[argv3,*[S/f'src/{p}.cpp' for p in ('healpix_sampling','euler','funcs','args','symmetries','matrix2d','filename','error','numerical_recipes','matrix1d','transformations','strings')],*sorted((S/'src/Healpix_2.15a').glob('*.cc'))]
flags=['-I'+str(S),'-std=c++17','-O3','-march=x86-64-v3','-ffp-contract=off','-DNDEBUG','-ffunction-sections','-fdata-sections','-pthread','-DH5_REAL_SELECTOR']
def compile_one(s):
    o=D/(s.stem+'.o'); sp.run(['g++',*flags,'-c',str(s),'-o',str(o)],check=True); return o
with ThreadPoolExecutor(max_workers=8) as pool:
    objects=list(pool.map(compile_one,sources))
exe=D/'selector'
sp.run(['g++','-Wl,--gc-sections','-pthread',*map(str,objects),'-o',str(exe)],check=True)
for o in objects: o.unlink()
inputs=[Path(__file__).resolve(), argv3,exe]
def receipt():
    return {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in inputs}
sha=receipt()
(D/'inputs.json').write_text(json.dumps(dict(source=SHA,files=sha),indent=2)+'\n')

def run(order,sym,frac,arm,rep):
    env={'PATH':'/usr/bin:/bin'}
    if arm=='check': env['RELION_BB1_CHECK']='1'
    if arm=='flat': env['RELION_H5_TREE']='0'
    out=sp.check_output(['taskset','-c','4',str(exe),str(order),sym,str(frac)],env=env,text=True,stderr=sp.STDOUT)
    name=f'{sym}-{order}-{frac}-{arm}-{rep}'
    (D/(name+'.log')).write_text(out)
    assert 'H5_REAL_SELECTOR_PASS' in out.splitlines(), name
    fp,=re.findall('^REAL_CALLS .+$',out,re.M)
    sigma,kept,visited=map(float,re.search(r'^WIDTH (.*)$',out,re.M)[1].split())
    t=[float(x) for x in re.findall(r'^REAL_TIME \d+ (\S+)$',out,re.M)]
    assert len(t)==(0 if arm=='check' else 7)
    marker=f'H5_TREE_CHECK coarse_order={order}' in out
    if arm=='check': assert marker == (frac<1.), name
    return fp,sigma,kept,visited,median(t) if t else None

rows=[]
for sym, order in [('C1',7),('D2',7),('C1',8),('D2',8)]:
    for frac in (0,.90,.99,1.01):  # 0 = sigma equal to one coarse step; others are fractions of the cull-angle limit
        fp,sig,k,v,_=run(order,sym,frac,'check',0)
        timings=[]
        for idx,arms in enumerate((('flat','tree'),('tree','flat'),('flat','tree')),1):
            d={a:run(order,sym,frac,a,idx) for a in arms}
            assert all(x[:3]==(fp,sig,k) for x in d.values()), (order,sym,frac)
            timings.append({a:x[-1] for a,x in d.items()})
        vals=[100*(r['tree']/r['flat']-1) for r in timings]
        row=dict(order=order,sym=sym,frac=frac,sigma_deg=sig,blocks_kept=k,blocks_visited=v,tree_engaged=frac<1,tree_delta_pct=vals,median_pct=median(vals),timings_us=timings)
        rows.append(row)
        print(f'{sym} {order} {frac:g} sigma={sig:.3f} kept={k:.2%} leaf={v:.2%} tree_delta={median(vals):+.1f}% (range {min(vals):+.1f}..{max(vals):+.1f})',flush=True)
check()
assert sha==receipt()
(D/'summary.json').write_text(json.dumps(rows,indent=2)+'\n')
print(f'H5_BREADTH_PASS {len(rows)} configurations',flush=True)
