#!/usr/bin/env bash
R=/opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh; cd /opt/relion-opt-tools/testbed/runs/BP8
FINAL=0 CKPT=17 KEEP=1 bash $R ab1/off2 BP8 plain RELION_BP8=0
FINAL=0 CKPT=17 bash $R ab2/on-nsys BP8 nsys
python3 - <<'E'
import sys,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
for h in (1,2):
    a=mrc_np.read_mrc(f'ab1/off2/run_it018_half{h}_class001.mrc')[0].astype(np.float64); b=mrc_np.read_mrc(f'ab1/off/run_it018_half{h}_class001.mrc')[0].astype(np.float64)
    d=np.abs(a-b); print(f'FLOOR off2-off half{h} max|d| {d.max():.3e} rms(d)/rms(map) {np.sqrt((d**2).mean()/(b**2).mean()):.3e} corr {np.corrcoef(a.ravel(),b.ravel())[0,1]:.9f}')
E
python3 - <<'E'
import csv
r=list(csv.DictReader(open('ab2/on-nsys/prof_1_cuda_gpu_kern_sum.csv'))); tot=sum(float(x['Total Time (ns)']) for x in r)
print('kernel total s %.1f'%(tot/1e9))
for x in r[:6]: print('  %5.1f%% %8.2fs n=%8s avg=%8.1fus %s'%(float(x['Time (%)']),float(x['Total Time (ns)'])/1e9,x['Instances'],float(x['Avg (ns)'])/1e3,x['Name'][:70]))
E
echo AB2_DONE
