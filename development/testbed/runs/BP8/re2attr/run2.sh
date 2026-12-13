#!/usr/bin/env bash
cd /opt/relion-opt-tools/testbed/runs/BP8/re2attr; unset TMPDIR
mkdir -p B; cd B
NTHREADS=1 bash ../a2_runs.sh $PWD RE2 1 on1@builds/BP8:RELION_BP9=0 off1@builds/BP8:RELION_BP8=0,RELION_FD1=0
cd ..; mkdir -p C; cd C
bash ../a2_runs.sh $PWD RE2 1 split1@builds/BP8:RELION_BP9=0,RELION_BP8_SPLIT=1
cd ..
python3 - <<'E'
import sys,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
rd=lambda p: mrc_np.read_mrc(p+'/run/run_it001_class001.mrc')[0].astype(np.float64)
def rr(x,y): return np.sqrt(((x-y)**2).mean()/(y**2).mean())
a=rd('B/RE2/on1/rep1'); b=rd('B/RE2/off1/rep1'); print('j1 on vs off', '%.2e'%rr(a,b))
c=rd('C/RE2/split1/rep1'); print('split1 vs j1 on %.2e  split1 vs j1 off %.2e'%(rr(c,a),rr(c,b)))
E
python3 -c "
import pathlib
for p in pathlib.Path('.').rglob('*.mrc'): p.unlink()"
