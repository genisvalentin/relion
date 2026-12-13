#!/bin/bash
# A7 slice 1 L2 parity + stage timers: same binary builds/A7, off = RELION_A7_LT=0, on = default (+ shape log).
cd "$(dirname "$0")"
bash a2_runs.sh $PWD "G3 RG3" 2 off@builds/A7:RELION_A7_LT=0 on@builds/A7:RELION_A7_LT_LOG=1
bash a2_runs.sh $PWD/timers "G3 RG3" 1 off@builds/A7:RELION_A7_LT=0,RELION_STAGE_TIMERS=1 on@builds/A7:RELION_A7_LT_LOG=1,RELION_STAGE_TIMERS=1
bash score.sh $PWD G3 RG3 > score.md 2>&1
python3 -c "
import pathlib
n=0
for p in pathlib.Path('.').rglob('*.mrc'): p.unlink(); n+=1
print('deleted', n, 'mrc')"
