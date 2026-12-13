#!/usr/bin/env bash
# FIX-TRPV5 screen: reference/mask from EMD-0607, deposited-pose reconstruction per half, correlation + postprocess.
set -uo pipefail
T=/opt/relion-opt-tools/testbed; DS=$T/datasets/EMPIAR-10256; O=$T/runs/EMPIAR-10256/deposited-poses
REL=/opt/relion-opt-tools/relion-fixed/bin; export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O; cd $DS
# mask: 15 A low-pass, threshold at the 97.5th percentile (~2.5% of the box: TRPV5 tetramer+CaM ~ 1.5-2%), extend 3, soft 6
THR=$(python3 -c "import sys,numpy as np; sys.path.insert(0,'$T/tools'); import mrc_np; print('%.5f'%np.percentile(mrc_np.read_mrc('emd_lp15.mrc')[0],97.5))")
[ -s mask.mrc ] || $REL/relion_mask_create --i emd_lp15.mrc --o mask.mrc --ini_threshold $THR --extend_inimask 3 --width_soft_edge 6 --angpix 1.059 > $O/mask.log 2>&1
[ -s reference.mrc ] || $REL/relion_image_handler --i emd_0607.map --o reference.mrc --lowpass 30 --angpix 1.059 > /dev/null
echo "mask threshold $THR"
for h in 1 2; do
  mpirun --allow-run-as-root -n 3 $REL/relion_reconstruct_mpi --i subset.star --o $O/half${h}_class001_unfil.mrc \
    --subset $h --ctf --sym C1 > $O/rec$h.log 2>&1 || { echo "REC_FAIL $h"; tr "\r" "\n" < $O/rec$h.log | tail -5; exit 1; }
done
python3 - <<E
import sys,numpy as np; sys.path.insert(0,'$T/tools'); import mrc_np
rd=lambda f: mrc_np.read_mrc(f)[0].astype(np.float64)
d=rd('$O/half1_class001_unfil.mrc')+rd('$O/half2_class001_unfil.mrc'); r=rd('emd_0607.map')
def lp(v,res=20,a=1.059):
    F=np.fft.fftn(v); f=np.fft.fftfreq(v.shape[0]); k=np.sqrt(f[:,None,None]**2+f[None,:,None]**2+f[None,None,:]**2); F[k>a/res]=0; return np.real(np.fft.ifftn(F))
cc=lambda a,b: float(((a-a.mean())*(b-b.mean())).sum()/np.sqrt(((a-a.mean())**2).sum()*((b-b.mean())**2).sum()))
D=lp(d); R=lp(r); print('cc20 deposited-pose vs EMD-0607 %.3f | x<->z transposed %.3f | mask frac %.4f'%(cc(D,R),cc(D,np.transpose(R,(2,1,0))),rd('mask.mrc').mean()))
E
$REL/relion_postprocess --mask $DS/mask.mrc --i $O/half1_class001_unfil.mrc --o $O/pp --angpix 1.059 --auto_bfac --autob_lowres 10 > $O/pp.log 2>&1
grep -E "FINAL RESOLUTION|randomize" $O/pp.log
echo DEP_DONE
