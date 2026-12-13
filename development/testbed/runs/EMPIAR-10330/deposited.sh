#!/usr/bin/env bash
# FIX-PFCRT-17K screen: reconstruct the DEPOSITED poses per half-set and postprocess with the fixture mask.
# Tells whether images + metadata (CTF, origins, pixel size, contrast) carry high-resolution signal.
set -uo pipefail
T=/opt/relion-opt-tools/testbed; DS=$T/datasets/EMPIAR-10330; O=$T/runs/EMPIAR-10330/deposited-poses
REL=/opt/relion-opt-tools/relion-fixed/bin; export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O; cd $DS
for h in 1 2; do
  mpirun --allow-run-as-root -n 3 $REL/relion_reconstruct_mpi --i subset.star --o $O/half${h}_class001_unfil.mrc \
    --subset $h --ctf --angpix 1.035 --sym C1 > $O/rec$h.log 2>&1 || { echo "REC_FAIL $h"; tr "\r" "\n" < $O/rec$h.log | grep -v "sec \.*~~" | tail -5; exit 1; }
done
$REL/relion_postprocess --mask $DS/mask.mrc --i $O/half1_class001_unfil.mrc --o $O/pp --angpix 1.035 --auto_bfac --autob_lowres 10 > $O/pp.log 2>&1
grep -E "FINAL RESOLUTION|randomize" $O/pp.log
python3 - $O/pp.star <<'E'
import sys
L=open(sys.argv[1]).read().split('\n'); i=[k for k,l in enumerate(L) if l.startswith('data_fsc')][0]
cols=[];rows=[]
for l in L[i+1:]:
    if l.startswith('_rln'): cols.append(l.split()[0])
    elif cols and l.strip() and not l.startswith(('loop_','#')):
        if l.startswith('data_'): break
        rows.append(l.split())
r=cols.index('_rlnAngstromResolution'); u=cols.index('_rlnFourierShellCorrelationUnmaskedMaps')
prev=None
for x in rows:
    a=float(x[r]); f=float(x[u])
    if prev and prev[1]>=0.143>f: print('unmasked 0.143 crossing ~%.2f A'%a); break
    prev=(a,f)
E
echo DEP_DONE
