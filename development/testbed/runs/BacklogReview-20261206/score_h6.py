#!/usr/bin/env python3
"""Score the H6 ABBA checkpoint screen. No corrected final-map quality claim."""
import csv
import json
from pathlib import Path
from statistics import median
import subprocess
import sys

import numpy as np

T = Path('/opt/relion-opt-tools/testbed')
V = Path('/workspace/projects/RELION-opt/RELION-CUDA-Development')
sys.path[:0] = [str(T/'tools'), str(V/'tools')]
from relopt.logs import parse_refine_log
from refine_report import read_star, kv
from euler_sym import euler_to_matrix
D = Path(__file__).resolve().parent/'H6'
ARM = ['warmup', 'base1', 'cand1', 'cand2', 'base2']
TABLE = 'run_it018_data.star'

def particles(p):
    d = read_star(p/TABLE)['particles']
    idx = {n: d['cols'].index(n) for n in ['rlnImageName', 'rlnRandomSubset', 'rlnAngleRot', 'rlnAngleTilt', 'rlnAnglePsi', 'rlnOriginXAngst', 'rlnOriginYAngst', 'rlnMaxValueProbDistribution', 'rlnNrOfSignificantSamples']}
    rows = sorted(d['rows'], key=lambda x:x[idx['rlnImageName']])
    keys = [(x[idx['rlnImageName']], x[idx['rlnRandomSubset']]) for x in rows]
    assert len(keys)==len(set(keys))==49_988
    data = {k:np.array([float(r[i]) for r in rows]) for k,i in idx.items() if k not in ('rlnImageName','rlnRandomSubset')}
    return keys, data

def measurements(a):
    p = D/a
    parsed = parse_refine_log(str(p/'run.log'))
    assert parsed['exit_code']==0 and len(parsed['iterations'])==1 and parsed['mpi_processes']==3 and parsed['threads_per_process']==4
    it, = parsed['iterations']; assert it['iteration']==18 and it['local_searches']
    order = kv(read_star(p/'run_it018_sampling.star'), 'sampling_general','rlnHealpixOrder',int)
    box = kv(read_star(p/'run_it018_half1_model.star'), 'model_general','rlnCurrentImageSize',int)
    assert (order,box)==(6,192), (a,order,box)
    monitor = list(csv.DictReader((p/'runmon.csv').open()))
    assert monitor and set(r['ac_online'] for r in monitor)=={'1'}, a
    active = [r for r in monitor if int(r['ncompute'])>0]; assert active
    cpu = median(int(r['cpu_mhz']) for r in active)
    sm = median(int(r['sm_mhz']) for r in active)
    pressure = int(monitor[-1]['cg_max_events'])-int(monitor[0]['cg_max_events'])
    throttled = (int(monitor[-1]['cg_throttled_us'])-int(monitor[0]['cg_throttled_us']))/1e6
    keys, data = particles(p)
    m = {'arm':a,'iteration':18,'order':order,'box':box,'resolution_A':it['current_resolution'],
         'wall_s':parsed['wall_seconds'],'estep_s':it['expectation_seconds'],
         'pmax_median':float(np.median(data['rlnMaxValueProbDistribution'])),
         'nsig_median':int(np.median(data['rlnNrOfSignificantSamples'])),
         'nsig_p90':float(np.percentile(data['rlnNrOfSignificantSamples'],90)),
         'cpu_mhz_median':cpu,'sm_mhz_median':sm,'cgroup_throttled_s':throttled,'cgroup_mem_max_delta':pressure}
    return m, keys, data

def poses(a,b):
    literal = (a['rlnAngleRot'] != b['rlnAngleRot']) | (a['rlnAngleTilt'] != b['rlnAngleTilt']) | (a['rlnAnglePsi'] != b['rlnAnglePsi'])
    A,B=(euler_to_matrix(*(d[k] for k in ('rlnAngleRot','rlnAngleTilt','rlnAnglePsi'))) for d in (a,b))
    theta=np.degrees(np.arccos(np.clip((np.sum(A*B,axis=(1,2))-1)/2,-1,1)))
    offset=np.hypot(a['rlnOriginXAngst']-b['rlnOriginXAngst'], a['rlnOriginYAngst']-b['rlnOriginYAngst'])
    return {'different_eulers':int(np.sum(literal)), 'angle_gt_1deg':int(np.sum(theta>1)),
            'angle_max_deg':float(np.max(theta)), 'offset_gt_0.5A':int(np.sum(offset>0.5)), 'offset_max_A':float(np.max(offset))}

m = {a:measurements(a) for a in ARM}
assert all(m[a][1]==m['base1'][1] for a in ARM)
summary={'runs':[m[a][0] for a in ARM], 'pairs':[]}
for a,b in [('base1','base2'),('base1','cand1'),('base2','cand2'),('cand1','cand2')]:
    x,y=m[a][0],m[b][0]
    summary['pairs'].append({'base':a,'arm':b,'wall_delta_pct':100*(y['wall_s']/x['wall_s']-1),
                             'estep_delta_pct':100*(y['estep_s']/x['estep_s']-1),**poses(m[a][2],m[b][2])})
for a in ARM:
    p=D/a
    subprocess.run([sys.executable,str(T/'tools/refine_report.py'),'table',str(p),'--md',str(p/'iteration.md'),'--json',str(p/'iteration.json')],check=True)
subprocess.run([sys.executable,str(T/'tools/refine_report.py'),'fsc',*[f'{a}={D/a}@it18' for a in ARM[1:]], '--md', str(D/'fsc.md'), '--svg', str(D/'fsc.svg'), '--diff', '--title','TRPV5-50K order-6 checkpoint replay (in-run FSC)'],check=True)
s=(json.dumps(summary,indent=2,allow_nan=False)+'\n')
(D/'summary.json').write_text(s)
print(s)
