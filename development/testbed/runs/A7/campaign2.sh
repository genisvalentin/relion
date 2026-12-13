#!/bin/bash
# Build builds/A0 (wp/A0-tf32) and rebuild builds/A2w (wp/A2-weights, slice 2b-2), then L2 campaigns:
#  A0:   same binary builds/A0, off = RELION_A0_TF32=0, tf = RELION_A0_TF32=1; G3 RG3 RE2, 2 reps interleaved; + timers rep
#  2b-2: same binary builds/A2w, off = RELION_A2_WKERN=0, on = default; G3 RG3 L5, 2 reps; + timers rep
set -uo pipefail
T=/opt/relion-opt-tools/testbed; R=$T/runs/A7
bash $R/build_a0.sh 2>&1 | tail -4
sed -i 's#(wp/A2-weights @ 18f23ed4)#(wp/A2-weights)#' $T/runs/A2w/build_a2w.sh
bash $T/runs/A2w/build_a2w.sh 2>&1 | tail -4
mkdir -p $T/runs/A0/parity $T/runs/A2w/s2b2
for d in $T/runs/A0/parity $T/runs/A2w/s2b2; do cp $R/parity/a2_runs.sh $R/parity/score.sh $R/parity/*.py $d/; done
cd $T/runs/A0/parity
bash a2_runs.sh $PWD "G3 RG3 RE2" 2 off@builds/A0:RELION_A0_TF32=0 on@builds/A0:RELION_A0_TF32=1
bash a2_runs.sh $PWD/timers "G3 RG3" 1 off@builds/A0:RELION_A0_TF32=0,RELION_STAGE_TIMERS=1 on@builds/A0:RELION_A0_TF32=1,RELION_STAGE_TIMERS=1
bash score.sh $PWD G3 RG3 RE2 > score.md 2>&1
cd $T/runs/A2w/s2b2
bash a2_runs.sh $PWD "G3 RG3 L5" 2 off@builds/A2w:RELION_A2_WKERN=0 on@builds/A2w
bash a2_runs.sh $PWD/timers "G3 RG3" 1 off@builds/A2w:RELION_A2_WKERN=0,RELION_STAGE_TIMERS=1 on@builds/A2w:RELION_STAGE_TIMERS=1
bash score.sh $PWD G3 RG3 L5 > score.md 2>&1
python3 -c "
import pathlib
n=0
for d in ['$T/runs/A0/parity','$T/runs/A2w/s2b2']:
    for p in pathlib.Path(d).rglob('*.mrc'): p.unlink(); n+=1
print('deleted', n, 'mrc')"
echo CAMPAIGN_DONE
