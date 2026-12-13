#!/usr/bin/env bash
# BP8 v3 (two cells) + FD1: order-6 and final-iteration replays, new vs all-off (same binary)
cd /opt/relion-opt-tools/testbed/runs/BP8
bash build.sh > build5.out 2>&1 || { tail -20 /opt/relion-opt-tools/testbed/builds/BP8/build.log; exit 1; }; tail -1 build5.out
R=/opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh; rm -rf ab5
FINAL=0 CKPT=17 KEEP=1 bash $R ab5/o6-new BP8 plain
FINAL=0 CKPT=17 KEEP=1 bash $R ab5/o6-off BP8 plain RELION_BP8=0 RELION_FD1=0
FINAL=1 CKPT=18 bash $R ab5/fin-new BP8 plain
FINAL=1 CKPT=18 bash $R ab5/fin-off BP8 plain RELION_BP8=0 RELION_FD1=0
for a in o6-new o6-off; do echo -n "$a "; tr '\r' '\n' < ab5/$a/run.log | grep -a "mpiFollowerWorking" | head -1; done
for a in fin-new fin-off; do echo -n "$a "; grep -a WALL ab5/$a/run.log; done
python3 - <<'E'
import sys,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
rd=lambda f: mrc_np.read_mrc(f)[0].astype(np.float64)
for h in (1,2):
    x=rd(f'ab5/o6-new/run_it018_half{h}_class001.mrc'); y=rd(f'ab5/o6-off/run_it018_half{h}_class001.mrc'); d=x-y
    print(f'new vs off half{h} rms(d)/rms {np.sqrt((d**2).mean()/(y**2).mean()):.3e}')
E
