#!/usr/bin/env python3
"""Score paired order-8 half-maps and verify the particle identities."""
from pathlib import Path
import json
import sys
import numpy as np

sys.path.insert(0, '/opt/relion-opt-tools/testbed/tools')
from compare_runs import compare_maps
from starfile_np import read_star


def metadata(star):
    loop=read_star(star).block('particles').first_loop
    cols={col.lstrip('_'):i for i,col in enumerate(loop.columns)}
    label='rlnImageName'
    fields=['rlnRandomSubset','rlnAngleRot','rlnAngleTilt','rlnAnglePsi',
            'rlnOriginXAngst','rlnOriginYAngst','rlnNrOfSignificantSamples','rlnMaxValueProbDistribution',
            'rlnLogLikeliContribution','rlnNormCorrection']
    idx=[cols[f] for f in fields]
    out={row[cols[label]]:tuple(float(row[i]) for i in idx) for row in loop.tokens}
    if len(out)!=1000 or len(loop.tokens)!=1000: raise ValueError('expected 1,000 unique particles')
    return fields,out


def compare(a,b):
    fields, left=metadata(a.with_name(a.name+'_data.star'))
    f, right=metadata(b.with_name(b.name+'_data.star'))
    assert fields==f and left.keys()==right.keys()
    d=np.array([left[k] for k in left])-np.array([right[k] for k in left])
    if not np.isfinite(d).all() or np.any(d[:,0]): raise ValueError('invalid or changed half assignment')
    pose=np.count_nonzero(np.any(d[:,1:6]!=0,axis=1))
    metrics=dict(zip(fields,np.abs(d).max(axis=0).tolist()))
    count=dict(zip(fields,np.count_nonzero(d,axis=0).tolist()))
    print('PARTICLES',a,b,pose,metrics,count,flush=True)
    halves={}
    for n in (1,2):
        suffix=f'_half{n}_class001.mrc'
        result=compare_maps(a.with_name(a.name+suffix),b.with_name(b.name+suffix))
        fsc=np.asarray(result['fsc'])
        assert fsc.size==min(result['shape'])//2+1 and np.isfinite(fsc).all() and fsc.min()>=.9999, result
        halves[n]=float(fsc.min())
    return dict(pose_diffs=int(pose), max_abs_delta=metrics, different_values=count, min_half_map_fsc=halves)


def main():
    root=Path(sys.argv[1]); rows=[]
    repeats=('repeat','repeat2','repeat3','repeat4') if '--noise-controls' in sys.argv[2:] else ('repeat',)
    for sym in ('C1','D2'):
        for i in (1,2):
            name=f'run_it{i:03d}'
            base=root/sym/'off'/name
            floor=[compare(base,root/sym/rep/name) for rep in repeats]
            for arm in ('on','check'):
                r=compare(base,root/sym/arm/name)
                rows.append(dict(symmetry=sym,iteration=i,arm=arm,result=r,repeat_controls=floor))
    report='high-order-parity-expanded.json' if len(repeats)>1 else 'high-order-parity.json'
    (root/report).write_text(json.dumps(rows,indent=2)+'\n')
    for row in rows:
        f=row['repeat_controls']; r=row['result']; key='rlnNrOfSignificantSamples'
        if row['arm']=='check':
            # This arm intentionally executes the full scan for every call.
            # Report downstream drift, but never use it as production parity
            # or timing evidence; its actual gate is the in-call BB1 assertion.
            if r['pose_diffs']>max(x['pose_diffs'] for x in f) or r['different_values'][key]>max(x['different_values'][key] for x in f):
                print('H5_DIAGNOSTIC_REPEAT_EXCEPTION',row['symmetry'],row['iteration'],r['pose_diffs'],r['different_values'][key])
            continue
        assert r['pose_diffs']<=max(x['pose_diffs'] for x in f), row
        assert r['different_values'][key]<=max(x['different_values'][key] for x in f), row
    print('H5_HIGH_ORDER_PRODUCTION_PARITY_PASS',sum(r['arm']=='on' for r in rows))

if __name__=='__main__': main()
