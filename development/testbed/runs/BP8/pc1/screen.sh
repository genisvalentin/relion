#!/usr/bin/env bash
# PC1 screen: (1) check mode on RE2/L5/G3 (bitwise cache vs projection); (2) TRPV5 order-6 replay on/off; (3) final iteration on/off
unset TMPDIR; T=/opt/relion-opt-tools/testbed; cd $T/runs/BP8/pc1; rm -rf chk ab
bash a2_runs.sh $PWD/chk "RE2 L5 G3" 1 chk@builds/PC1:RELION_PC1_CHECK=1
grep -a -h "^PC1\|EXIT_CODE" chk/*/chk/rep1/regime.log
R=$T/runs/TRPV5P/replay.sh
FINAL=0 CKPT=17 KEEP=1 bash $R $PWD/ab/on PC1 plain
FINAL=0 CKPT=17 KEEP=1 bash $R $PWD/ab/off PC1 plain RELION_PC1=0
for a in on off; do echo -n "$a "; tr '\r' '\n' < ab/$a/run.log | grep -a "mpiFollowerWorking" | head -1; grep -a "^PC1" ab/$a/run.log | head -2; done
python3 - <<'E'
import sys,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
rd=lambda f: mrc_np.read_mrc(f)[0].astype(np.float64)
for h in (1,2):
    x=rd(f'ab/on/run_it018_half{h}_class001.mrc'); y=rd(f'ab/off/run_it018_half{h}_class001.mrc'); d=x-y
    print(f'on vs off half{h} rms(d)/rms {np.sqrt((d**2).mean()/(y**2).mean()):.3e}')
E
FINAL=1 CKPT=18 bash $R $PWD/ab/fin-on PC1 plain
FINAL=1 CKPT=18 bash $R $PWD/ab/fin-off PC1 plain RELION_PC1=0
python3 -c "
import pathlib
for p in pathlib.Path('.').rglob('*.mrc'): p.unlink()"
echo PC1_SCREEN_DONE
