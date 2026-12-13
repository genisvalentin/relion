#!/usr/bin/env bash
# v7 head: order-6 replay under nsys; GPU busy union (kernels+copies) per rank vs E-step wall
unset TMPDIR; cd /opt/relion-opt-tools/testbed/runs/BP8; rm -rf busy
FINAL=0 CKPT=17 bash /opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh busy/o6 BP8 nsys
FINAL=0 CKPT=17 bash /opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh busy/o6plain BP8 plain
tr '\r' '\n' < busy/o6plain/run.log | grep -a mpiFollowerWorking | head -1
tr '\r' '\n' < busy/o6/run.log | grep -a mpiFollowerWorking | head -1
for r in busy/o6/prof_*.nsys-rep; do /opt/cuda/current/bin/nsys export -t sqlite -o ${r%.nsys-rep}.sqlite -f true $r >/dev/null 2>&1; done
cd /workspace/projects/RELION-opt/RELION-CUDA-Development/tools && for s in /opt/relion-opt-tools/testbed/runs/BP8/busy/o6/prof_*.sqlite; do python3 -m relopt nsys $s --md 2>&1 | head -30; done
python3 - <<'E'
import sqlite3,glob
for f in sorted(glob.glob('/opt/relion-opt-tools/testbed/runs/BP8/busy/o6/prof_*.sqlite')):
    c=sqlite3.connect(f); iv=[]
    for t in ('CUPTI_ACTIVITY_KIND_KERNEL','CUPTI_ACTIVITY_KIND_MEMCPY','CUPTI_ACTIVITY_KIND_MEMSET'):
        try: iv+=c.execute(f'select start,end from {t}').fetchall()
        except Exception: pass
    if not iv: continue
    iv.sort(); u=0; s,e=iv[0]
    for a,b in iv[1:]:
        if a>e: u+=e-s; s,e=a,b
        else: e=max(e,b)
    u+=e-s; span=(max(b for a,b in iv)-min(a for a,b in iv))
    k=sum(b-a for a,b in c.execute('select start,end from CUPTI_ACTIVITY_KIND_KERNEL').fetchall())
    print(f.split('/')[-1],'span %.1f s  busy union %.1f s (%.0f%%)  kernel sum %.1f s'%(span/1e9,u/1e9,100*u/span,k/1e9))
E
python3 -c "
import pathlib
for p in pathlib.Path('/opt/relion-opt-tools/testbed/runs/BP8/busy').rglob('*'):
    if p.suffix in ('.sqlite','.nsys-rep'): p.unlink()"
