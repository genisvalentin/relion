import json,re,statistics
from pathlib import Path
r=Path(__file__).resolve().parent;old=r.parent/'T1-accuracy-reuse'; out={}
for mode in ('control','reuse'):
    data=[]
    for d,n in ((old,mode),(r,mode+'-r2'),(r,mode+'-r3')):
        s=(d/(n+'.log')).read_text(); wall=float(re.search(r'^WALL_SECONDS (\S+)$',s,re.M)[1]); j=json.loads((d/(n+'.stages.json')).read_text());
        acc=j['nested_union_ns']['accuracy_compute']/1e9
        sha=re.search(r'^BINARY_SHA256 (\S+)$',s,re.M)[1];load=re.search(r'^HOST_LOADAVG ([^\n]+)',s,re.M)[1];
        data.append(dict(wall_s=wall,accuracy_s=acc,sha256=sha,load=load))
    out[mode]=dict(runs=data,wall_median_s=statistics.median(x['wall_s'] for x in data),accuracy_median_s=statistics.median(x['accuracy_s'] for x in data))
assert len({v['sha256'] for d in out.values() for v in d['runs']})==1
for stage in ('wall','accuracy'):
    k=stage+'_median_s'; out[stage+'_median_reduction_pct']=100*(1-out['reuse'][k]/out['control'][k])
(r/'summary.json').write_text(json.dumps(out,indent=2)+'\n');print(json.dumps(out,indent=2))
