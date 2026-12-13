#!/usr/bin/env bash
# floor for association changes: BB7 off (per-pixel atomics) vs BB7 on, both BP8 off
R=/opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh; cd /opt/relion-opt-tools/testbed/runs/BP8
FINAL=0 CKPT=17 KEEP=1 bash $R ab1/bb7off BP8 plain RELION_BP8=0 RELION_BB7_BPAGG=0
python3 - <<'E'
import sys,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
rd=lambda f: mrc_np.read_mrc(f)[0].astype(np.float64)
for a,b in (('bb7off','off'),('on','off'),('on','bb7off')):
    for h in (1,2):
        x=rd(f'ab1/{a}/run_it018_half{h}_class001.mrc'); y=rd(f'ab1/{b}/run_it018_half{h}_class001.mrc'); d=x-y
        print(f'{a} vs {b} half{h} rms(d)/rms {np.sqrt((d**2).mean()/(y**2).mean()):.3e}')
E
