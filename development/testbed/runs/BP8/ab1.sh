#!/usr/bin/env bash
# BP8 screen on FIX-TRPV5-50K: order-6 iteration replay (it18 from it017), same binary on/off, maps kept for comparison
R=/opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh; cd /opt/relion-opt-tools/testbed/runs/BP8
FINAL=0 CKPT=17 KEEP=1 bash $R ab1/on BP8 plain
FINAL=0 CKPT=17 KEEP=1 bash $R ab1/off BP8 plain RELION_BP8=0
for a in on off; do echo -n "$a "; tr '\r' '\n' < ab1/$a/run.log | grep -a "mpiFollowerWorking" | head -1; done
python3 - <<'E'
import sys,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
for h in (1,2):
    a=mrc_np.read_mrc(f'ab1/on/run_it018_half{h}_class001.mrc')[0].astype(np.float64); b=mrc_np.read_mrc(f'ab1/off/run_it018_half{h}_class001.mrc')[0].astype(np.float64)
    d=np.abs(a-b); print(f'half{h} max|d| {d.max():.3e} rms(d)/rms(map) {np.sqrt((d**2).mean()/(b**2).mean()):.3e} corr {np.corrcoef(a.ravel(),b.ravel())[0,1]:.9f}')
E
echo AB1_DONE
