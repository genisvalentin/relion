#!/usr/bin/env bash
# FIX-PFCRT-17K qualification: acquisition gates, then the native baseline on the v6 head (builds/INTB),
# postprocess, posterior-breadth table per iteration, cleanup (keeps last checkpoint half maps for replays).
set -uo pipefail
T=/opt/relion-opt-tools/testbed; D=$T/runs/EMPIAR-10330/${NAME:-baseline-17k-r1}; B=${BUILD:-INTB}
[ -n "${SKIP_ACQ:-}" ] || bash $T/datasets/EMPIAR-10330/acquire.sh || { echo ACQUIRE_FAIL; exit 1; }
( cd $T/datasets/EMPIAR-10330 && sha256sum -c --quiet reference.sha256 subset.sha256 subset-star.sha256 ) || { echo INPUT_HASH_FAIL; exit 1; }
[[ -e $D ]] && { echo "$D exists"; exit 2; }
[[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline"; exit 3; }
mkdir -p $D; cp $T/builds/$B/source.sha $D/; cp $T/fixtures/PFCRT17K.sh $D/command.sh; echo "EXTRA_FLAGS=${EXTRA_FLAGS:-}" > $D/arm_env.txt
( for v in ${!RELION_@}; do unset "$v"; done; unset GPU_LOCK_ALLOW_BUSY
  flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run EXTRA_FLAGS="${EXTRA_FLAGS:-}" \
    LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 bash -c "bash $T/tools/runmon.sh $D/runmon.csv \$\$ & m=\$!; bash $T/fixtures/PFCRT17K.sh; rc=\$?; kill \$m; exit \$rc" ) > $D/run.log 2>&1
grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/run.log
bash $T/tools/postproc_pfcrt17k.sh $D/run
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
python3 $T/tools/refine_report.py table $D/run --md 2>/dev/null | tail -40 || true
python3 - <<E
import pathlib,re
d=pathlib.Path('$D/run'); its=sorted({int(m.group(1)) for p in d.glob('run_it*_optimiser.star') for m in [re.match(r'run_it(\d+)_',p.name)]})
keep={f'run_it{its[-2]:03d}_half1_class001.mrc',f'run_it{its[-2]:03d}_half2_class001.mrc'} if len(its)>1 else set()
n=0
for p in d.glob('run_it*.mrc'):
    if p.name not in keep: p.unlink(); n+=1
for p in list(d.rglob('*.bild'))+list(d.rglob('*.sqlite'))+list(d.rglob('*.qdstrm')): p.unlink(); n+=1
print('kept checkpoint maps', sorted(keep), 'deleted', n)
E
# (not clean_run.sh: it would also delete the kept checkpoint maps)
echo BASELINE_DONE
