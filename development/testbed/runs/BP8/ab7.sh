#!/usr/bin/env bash
# WV1 screen: same binary RELION_WV1 on/off (BP8+FD1 on)
cd /opt/relion-opt-tools/testbed/runs/BP8
bash build.sh > build7.out 2>&1 || { grep -B2 -A6 " error" /opt/relion-opt-tools/testbed/builds/BP8/build.log | head -30; exit 1; }; tail -1 build6.out
R=/opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh; rm -rf ab7
FINAL=0 CKPT=17 KEEP=1 bash $R ab7/fd1 BP8 plain
FINAL=0 CKPT=17 KEEP=1 bash $R ab7/nofd1 BP8 plain RELION_FD1=0
for a in fd1 nofd1; do echo -n "$a "; tr '\r' '\n' < ab7/$a/run.log | grep -a "mpiFollowerWorking" | head -1; done
python3 - <<'E'
import sys,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
rd=lambda f: mrc_np.read_mrc(f)[0].astype(np.float64)
for h in (1,2):
    x=rd(f'ab7/fd1/run_it018_half{h}_class001.mrc'); y=rd(f'ab7/nofd1/run_it018_half{h}_class001.mrc'); d=x-y
    print(f'fd1 vs nofd1 half{h} rms(d)/rms {np.sqrt((d**2).mean()/(y**2).mean()):.3e}')
# sigma2 noise spectra from model.star
import re
def sig(f):
    out=[]; t=open(f).read(); b=t.index('data_model_optics_group_1'); seg=t[b:].split('data_',2)[1]
    for l in seg.split('\n'):
        p=l.split()
        if len(p)>=3 and p[0].isdigit(): out.append(float(p[2]))
    return np.array(out)
a=sig('ab7/fd1/run_it018_half1_model.star'); b=sig('ab7/nofd1/run_it018_half1_model.star')
print('sigma2 spectrum max rel diff %.3e'%(np.max(np.abs(a-b)/np.maximum(np.abs(b),1e-30))))
E
