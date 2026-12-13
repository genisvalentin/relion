#!/usr/bin/env bash
# FIX-TRPV5-20K: input hashes, then the native baseline on the v6 head (builds/INTB),
# postprocess, posterior-breadth table per iteration, cleanup (keeps last checkpoint half maps for replays).
set -uo pipefail
T=/opt/relion-opt-tools/testbed; D=$T/runs/EMPIAR-10256/${NAME:-baseline-20k-r1}; B=${BUILD:-INTB}; FX=${FIXTURE:-TRPV5-20K}; SUB=${SUBSET:-subset}
( cd $T/datasets/EMPIAR-10256 && sha256sum -c --quiet reference.sha256 $SUB.sha256 $SUB-star.sha256 ) || { echo INPUT_HASH_FAIL; exit 1; }
[[ -e $D ]] && { echo "$D exists"; exit 2; }
[[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline"; exit 3; }
mkdir -p $D; cp $T/builds/$B/source.sha $D/; cp $T/fixtures/$FX.sh $D/command.sh; echo "EXTRA_FLAGS=${EXTRA_FLAGS:-}" > $D/arm_env.txt
( for v in ${!RELION_@}; do unset "$v"; done; unset GPU_LOCK_ALLOW_BUSY
  flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run EXTRA_FLAGS="${EXTRA_FLAGS:-}" \
    LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 bash -c "bash $T/tools/runmon.sh $D/runmon.csv \$\$ & m=\$!; bash $T/fixtures/$FX.sh; rc=\$?; kill \$m; exit \$rc" ) > $D/run.log 2>&1
grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/run.log
bash $T/tools/postproc_trpv5.sh $D/run
python3 - $D/run <<'E'
# halves honoured + per-iteration posterior breadth (the reason for this fixture)
import sys,pathlib,re,statistics as st
d=pathlib.Path(sys.argv[1])
def rows(f):
    cols=[];out=[];blk=None
    for l in open(f):
        s=l.strip()
        if s.startswith('data_'): blk=s; continue
        if blk!='data_particles': continue
        if s.startswith('_rln'): cols.append(s.split()[0]); continue
        if s and not s.startswith(('loop_','#')): out.append(s.split())
    return cols,out
c,r=rows(d/'run_it000_data.star'); h=c.index('_rlnRandomSubset')
print('it000 halves', {k:sum(1 for x in r if x[h]==k) for k in ('1','2')}, 'n', len(r))
print('it  order  pmax_median  pmax_p10  nsig_median  nsig_p90')
for f in sorted(d.glob('run_it*_data.star')):
    it=int(re.search(r'it(\d+)',f.name).group(1))
    if it==0: continue
    c,r=rows(f); p=sorted(float(x[c.index('_rlnMaxValueProbDistribution')]) for x in r); n=sorted(int(float(x[c.index('_rlnNrOfSignificantSamples')])) for x in r)
    s=open(d/f'run_it{it:03d}_sampling.star').read(); o=re.search(r'_rlnHealpixOrder\s+(\d+)',s).group(1)
    print(f'{it:3d}  {o:>5}  {st.median(p):11.3f}  {p[len(p)//10]:8.3f}  {st.median(n):11.0f}  {n[9*len(n)//10]:8d}')
E
python3 - $D/run $SUB <<'E2'
# poses vs deposited: exact (CaM placed right) and modulo C4 about z (channel placed right)
import sys,pathlib,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import euler_sym as es
K=('_rlnAngleRot','_rlnAngleTilt','_rlnAnglePsi')
def poses(f):
    cols=[];out={};blk=None
    for l in open(f):
        s=l.strip()
        if s.startswith('data_'): blk=s; continue
        if blk!='data_particles': continue
        if s.startswith('_rln'): cols.append(s.split()[0]); continue
        if s and not s.startswith(('loop_','#')):
            x=s.split(); out[x[cols.index('_rlnImageName')]]=es.euler_to_matrix(*[float(x[cols.index(k)]) for k in K])
    return out
dep=poses('/opt/relion-opt-tools/testbed/datasets/EMPIAR-10256/'+sys.argv[2]+'.star')
Z=[es.rotation_matrix_axis(90*k,np.array([0,0,1.])) for k in range(4)]
ang=lambda M: np.degrees(np.arccos(np.clip((np.trace(M)-1)/2,-1,1)))
d=pathlib.Path(sys.argv[1])
print('pose vs deposited:  file  median_exact  <10_exact  median_modC4  <10_modC4  CaM_mode_share(0/90/180/270)')
for f in sorted(d.glob('run_it*_data.star'))[1::3]+[d/'run_data.star']:
    if not f.exists(): continue
    p=poses(f); e=[];m=[];mode=[0,0,0,0]
    for k,A in p.items():
        B=dep[k]; a=[ang(A.T@(B@Zk)) for Zk in Z]; j=int(np.argmin(a)); e.append(a[0]); m.append(a[j]); mode[j]+=1
    e=np.array(e); m=np.array(m); n=len(e)
    print(f'{f.name:24s} {np.median(e):6.1f} {(e<10).mean():6.2f} {np.median(m):6.1f} {(m<10).mean():6.2f}  '+'/'.join('%.2f'%(x/n) for x in mode))
E2
python3 $T/tools/refine_report.py table $D/run --md 2>/dev/null | tail -40 || true
python3 - <<E
import pathlib,re
d=pathlib.Path('$D/run'); its=sorted({int(m.group(1)) for p in d.glob('run_it*_optimiser.star') for m in [re.match(r'run_it(\d+)_',p.name)]})
keep={f'run_it{i:03d}_half{h}_class001.mrc' for i in its[-int('${KEEP_CKPTS:-1}')-1:-1] for h in (1,2)} if len(its)>1 else set()
n=0
for p in d.glob('run_it*.mrc'):
    if p.name not in keep: p.unlink(); n+=1
for p in list(d.rglob('*.bild'))+list(d.rglob('*.sqlite'))+list(d.rglob('*.qdstrm')): p.unlink(); n+=1
print('kept checkpoint maps', sorted(keep), 'deleted', n)
E
# (not clean_run.sh: it would also delete the kept checkpoint maps)
echo BASELINE_DONE
