#!/usr/bin/env bash
# RE2 map-gap attribution: same binary (builds/BP8), arms on / bp8off / fd1off / off, 2 reps; map rel-RMS matrix
cd /opt/relion-opt-tools/testbed/runs/BP8/re2attr; unset TMPDIR
bash a2_runs.sh $PWD RE2 2 on@builds/BP8:RELION_BP9=0 bp8off@builds/BP8:RELION_BP8=0 fd1off@builds/BP8:RELION_BP9=0,RELION_FD1=0 off@builds/BP8:RELION_BP8=0,RELION_FD1=0
python3 - <<'E'
import sys,numpy as np,itertools; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
rd=lambda a,r: mrc_np.read_mrc(f'RE2/{a}/rep{r}/run/run_it001_class001.mrc')[0].astype(np.float64)
A=['on','bp8off','fd1off','off']; M={(a,r):rd(a,r) for a in A for r in (1,2)}
def rr(x,y): return np.sqrt(((x-y)**2).mean()/(y**2).mean())
for a in A: print(f'{a} rep1 vs rep2 {rr(M[a,1],M[a,2]):.2e}')
for a,b in itertools.combinations(A,2): print(f'{a} vs {b} (rep1) {rr(M[a,1],M[b,1]):.2e}  (rep2) {rr(M[a,2],M[b,2]):.2e}')
E
python3 -c "
import pathlib
for p in pathlib.Path('.').rglob('*.mrc'): p.unlink()"
