from pathlib import Path
from collections import Counter
import csv, json, math, re, statistics, subprocess
import numpy as np

root = Path(__file__).resolve().parent
tb = root.parent.parent
variants = ('INT2', 'Q2-diff2-ceil')
report = {}
def stats(xs):
    x = np.array(xs)
    return dict(median=float(np.median(x)), iqr=float(np.percentile(x,75)-np.percentile(x,25)), values=x.tolist())
def parity(a,b,rtol=1e-4):
    x,y = (np.fromfile(p,dtype='<f4').astype(float) for p in (a,b))
    assert x.size and x.size == y.size and np.isfinite(x).all() and np.isfinite(y).all(), (a,b)
    ab = abs(x-y); rel = ab/np.maximum(abs(x),1e-20)
    out = dict(elements=len(x), max_abs=ab.max().item(), max_rel=rel.max().item(), unequal=int(np.count_nonzero(ab)), above=int(np.count_nonzero(rel>rtol)))
    assert not out['above'], (a,b,out)
    return out

if (root/'replay').is_dir():
    p=root/'replay'
    replay = {r: parity(p/f'{r}_INT2.f32',p/f'{r}_Q2-diff2-ceil.f32') for r in ('G3','L5')}
    exact = {}
    for i in range(1,4):
        a,b = (p/f'exact_{v}_rep{i}' for v in variants)
        for x in sorted(a.glob('*.f32')):
            k=x.stem
            n=parity(x,b/x.name)
            if k.endswith(('_fine','_CC_coarse')):
                assert not n['unequal'], (k,n)
            d=exact.setdefault(k,dict(parity=[],baseline_us=[],q2_us=[])); d['parity'].append(n)
        for d, key in ((a,'baseline_us'),(b,'q2_us')):
            for line in (d/'timing.log').read_text().splitlines():
                pixels,k,n,*times=line.split()
                assert len(times)==8
                exact[f'{pixels}_{k}'][key].append(statistics.median(map(float,times[1:])))
    for results in exact.values():
        for key in ('baseline_us','q2_us'): results[key]=stats(results[key])
    report['replay']=replay; report['exact']=exact

if (root/'l2').is_dir():
    gates=json.loads((tb/'fixtures/thresholds_pad1.json').read_text())['regimes']
    l2={}
    for r in ('G3','L5'):
        rd=root/'l2'/r; version=('INT2-bench','Q2-diff2-ceil'); tv={}
        for v in version:
            wall=[]; es=[]
            for i in range(1,4):
                log=(rd/v/f'rep{i}/run.log').read_text(); assert '\nEXIT_CODE 0\n' in log
                wall.append(float(re.search(r'^WALL_SECONDS (\S+)',log,re.M)[1]))
                es.append(float(re.findall(r'^expectation\s*:\s*(\S+)',log,re.M)[-1]))
            tv[v]=dict(wall=stats(wall),estep=stats(es))
        comparisons=[]
        for i in range(1,4):
            a,b=(rd/v/f'rep{i}' for v in version)
            out = rd/f'compare_rep{i}.json'
            subprocess.run(['python3',str(tb/'tools/compare_runs.py'),str(a/'run_it001_data.star'),str(b/'run_it001_data.star'),'--mapA',str(a/'run_it001_class001.mrc'),'--mapB',str(b/'run_it001_class001.mrc'),'--json',str(out)],check=True)
            comparisons.append(json.loads(out.read_text()))
        launches_by_build={}
        for v in version:
            p=rd/v/'trace/launches.tsv'
            launches=Counter()
            with p.open() as f:
                for row in csv.DictReader(f,delimiter='\t'):
                    name=subprocess.check_output(['c++filt',row['kernel']],text=True).split('(')[0].removeprefix('void ')
                    launches[name,int(row['pixels']),int(row['block_x'])]+=int(row['count'])
            assert launches, p
            launches_by_build[v]=[dict(kernel=k,pixels=p,block=b,count=n) for (k,p,b),n in sorted(launches.items())]
        def metrics(c):
            m=c['A_vs_B']; a=m['angdist_geodesic_deg']
            assert m['n_matched'] == m['n_A'] == m['n_B'] == 1000
            def absmax(key):
                s=m[key]
                return max(abs(s['min']),abs(s['max']))
            fsc=c['maps']['fsc']
            assert fsc and all(x is not None and math.isfinite(x) for x in fsc)
            return dict(ang_p95_deg=a['p95'],frac_gt_1deg=a['frac_gt_1deg'],shift_max_A=m['shift_diff_angst']['max'],dpmax_absmax=absmax('delta_maxValueProbDistribution'),dloglik_absmax=absmax('delta_LogLikeliContribution'),map_fsc_min=min(fsc))
        measured=[metrics(c) for c in comparisons]
        limits=gates[r]['exact_thresholds']
        passed=all(math.isfinite(v) and (v>=limits[k] if k=='map_fsc_min' else v<=limits[k]) for m in measured for k,v in m.items())
        l2[r]=dict(timing=tv,measurements=measured,comparisons=comparisons,passed=passed,gate=limits,launches=launches_by_build)
    report['l2']=l2
(root/'score.json').write_text(json.dumps(report,indent=2)+'\n')
if 'l2' in report and not all(r['passed'] for r in report['l2'].values()):
    raise SystemExit('pad-1 parity gate not passed')
