#!/usr/bin/env bash
# profile BP8+FD1 build on the order-6 replay; plus final-iteration plain on/off
R=/opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh; cd /opt/relion-opt-tools/testbed/runs/BP8; rm -rf p2
FINAL=0 CKPT=17 bash $R p2/o6-timers BP8 timers
FINAL=0 CKPT=17 bash $R p2/o6-nsys BP8 nsys
FINAL=1 CKPT=18 bash $R p2/fin-new BP8 plain
FINAL=1 CKPT=18 bash $R p2/fin-off BP8 plain RELION_BP8=0 RELION_FD1=0
for a in fin-new fin-off; do echo -n "$a "; grep -a WALL p2/$a/run.log; done
python3 - <<'E'
import csv,glob
for f in sorted(glob.glob('p2/o6-nsys/prof_*_cuda_gpu_kern_sum.csv')):
    r=list(csv.DictReader(open(f))); tot=sum(float(x['Total Time (ns)']) for x in r)
    if tot<1e9: continue
    print(f,'total s %.1f'%(tot/1e9))
    for x in r[:8]: print('  %5.1f%% %8.2fs n=%8s avg=%8.1fus %s'%(float(x['Time (%)']),float(x['Total Time (ns)'])/1e9,x['Instances'],float(x['Avg (ns)'])/1e3,x['Name'][:70]))
E
grep -a "^STAGE" p2/o6-timers/run.log | sort | awk '{print}' > p2/stages.txt; echo PROF2_DONE
