#!/usr/bin/env bash
R=/opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh; cd /opt/relion-opt-tools/testbed/runs/BP8; rm -rf p3
FINAL=0 CKPT=17 bash $R p3/o6-timers BP8 timers RELION_WV1=0
FINAL=0 CKPT=17 bash $R p3/o6-nsys BP8 nsys RELION_WV1=0
awk -F, 'NR>1{u+=$13;n++} END{print "gpu_util_avg",u/n}' p3/o6-timers/runmon.csv
python3 - <<'E'
import re,collections
agg=collections.OrderedDict()
for l in open('p3/o6-timers/run.log',errors='replace'):
    m=re.match(r'STAGE (.*?)\s+wall_s\s+([\d.]+)\s+cpu_s\s+([\d.]+)\s+calls\s+(\d+)',l)
    if m: a=agg.setdefault(m.group(1).strip(),[0,0]); a[0]+=float(m.group(2)); a[1]+=float(m.group(3))
for k,(w,c) in agg.items(): print('  %-42s wall %7.1f cpu %7.1f'%(k,w,c))
import csv,glob
for f in sorted(glob.glob('p3/o6-nsys/prof_*_cuda_gpu_kern_sum.csv')):
    r=list(csv.DictReader(open(f))); tot=sum(float(x['Total Time (ns)']) for x in r)
    if tot<1e9: continue
    print(f,'kernel total s %.1f'%(tot/1e9))
    for x in r[:8]: print('  %5.1f%% %8.2fs avg=%8.1fus %s'%(float(x['Time (%)']),float(x['Total Time (ns)'])/1e9,float(x['Avg (ns)'])/1e3,x['Name'][:60]))
E
