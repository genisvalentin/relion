#!/usr/bin/env python3
"""Run the predeclared H5 screen under the common testbed lock (no GPU)."""
import json
import os
from pathlib import Path
import statistics as st
import subprocess as sp
import sys

D = Path(sys.argv[1]).resolve()
sp.run(['sha256sum','-c','sha256'],cwd=D,check=True)
base = {k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
base['OMP_NUM_THREADS']='1'
rows=[]
for order in (7,8,9):
    for sym in ('C1','D2'):
        data={}
        def invoke(label, binary, mode, **values):
            cmd=[str(D/binary),str(order),sym,mode]
            p=sp.run(cmd,env=base|values,check=True,text=True,capture_output=True)
            with (D/f'{order}-{sym}.out').open('a') as log:
                log.write(f'{label} {values}\n{p.stdout}{p.stderr}')
            return [s.split() for s in p.stdout.splitlines()]
        checks=[invoke('verify-'+b,b,'verify', RELION_BB1_CHECK='1') for b in ('stock','lazy','profile')]
        assert all(c[1][0]=='VERIFY' and c[1][1]=='102' for c in checks)
        assert len({c[1][2] for c in checks})==1 and int(checks[-1][1][3])>=2
        config=checks[0][0]
        blocks=int(config[4])
        for label,b,values in (('stock','stock',{}),('lazy','lazy',{}),('profile','profile',{}),
                                ('lazy-repeat','lazy',{}),('stock-repeat','stock',{}),('full','lazy',{'RELION_BB1_CULL':'0'})):
            readings=invoke(label,b,'time',**values)[1:]
            assert len(readings)==5 and all(x[0]=='TIME' and x[1]=='256' for x in readings)
            data[label]=[list(map(int,x[1:])) for x in readings]
        assert len({x[2] for group in data.values() for x in group})==1
        prof=data['profile']
        assert all(x[4]==blocks*x[0] and x[5]>0 and x[6]==0 for x in prof)
        med={k:st.median(x[1]/x[0]/1e3 for x in r) for k,r in data.items()}
        scan=st.median(x[3]/x[0]/1e3 for x in prof)
        row=dict(order=order,sym=sym,directions=int(config[3]),blocks=blocks,verified=102,
                 nearest_fallbacks=int(checks[-1][1][3]), stock_cache_build_ms=int(config[5])/1e6,
                 med_us=med, traversal_us=scan, traversal_fraction=st.median(x[3]/x[1] for x in prof),
                 leaves_per_query=st.median(x[5]/x[0] for x in prof))
        rows.append(row)
        print(row,flush=True)
        (D/'summary.json').write_text(json.dumps(rows,indent=2)+'\n')
assert len(rows)==6
print('H5_HOST_SCREEN_PASS')
