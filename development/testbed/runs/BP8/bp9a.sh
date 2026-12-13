#!/usr/bin/env bash
# BP9 screen: (1) captured TRPV5 particle: accuracy + ncu time/L2 reductions for variants; (2) build; (3) RE2 multi-dump accuracy;
# (4) TRPV5 order-6 replay BP9 on/off (same binary)
set -uo pipefail; unset TMPDIR
T=/opt/relion-opt-tools/testbed; cd $T/runs/BP8; NCU=/opt/cuda/current/bin/ncu
L="flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh"
for v in bp9_r bp9_r1c bp9_r88 bp9_r1c88; do
  echo "== $v"; $L /tmp/$v bp.dump | grep -E "^(real|imag|weight)"
  $L $NCU --kernel-name regex:"bp8|bp9" --metrics gpu__time_duration.sum,lts__t_sectors_srcunit_tex_op_red.sum,launch__registers_per_thread,sm__warps_active.avg.pct_of_peak_sustained_active /tmp/$v bp.dump 2>&1 | grep -E "bp8|bp9|duration|red.sum|registers|warps" | sed 's/(const float.*//'
done
bash build.sh > build9.out 2>&1 || { grep -B2 -A6 " error" $T/builds/BP8/build.log | head -30; exit 1; }; tail -1 build9.out
mkdir -p re2dump && rm -f re2dump/*
( for v in ${!RELION_@}; do unset "$v"; done
  $L env RELION_BIN=$T/builds/BP8/bin OUTDIR=$T/runs/BP8/re2dump/run RELION_BP9=0 RELION_BP8_DUMP=$T/runs/BP8/re2dump/bp.dump RELION_BP8_DUMP_N=8 RELION_BP8_DUMP_STEP=113 RELION_BP8_DUMP_AT=40 \
    LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 bash $T/fixtures/regimes/RE2.sh ) > re2dump/run.log 2>&1
grep -a "WALL\|EXIT" re2dump/run.log
for f in re2dump/bp.dump.*; do echo "== $f"; $L /tmp/bp9_r $f | grep -E "^img|^(real|weight)"; done
R=$T/runs/TRPV5P/replay.sh; rm -rf ab9
FINAL=0 CKPT=17 KEEP=1 bash $R ab9/bp9 BP8 plain
FINAL=0 CKPT=17 KEEP=1 bash $R ab9/bp8 BP8 plain RELION_BP9=0
for a in bp9 bp8; do echo -n "$a "; tr '\r' '\n' < ab9/$a/run.log | grep -a "mpiFollowerWorking" | head -1; done
python3 - <<'E'
import sys,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
rd=lambda f: mrc_np.read_mrc(f)[0].astype(np.float64)
for h in (1,2):
    x=rd(f'ab9/bp9/run_it018_half{h}_class001.mrc'); y=rd(f'ab9/bp8/run_it018_half{h}_class001.mrc'); d=x-y
    print(f'bp9 vs bp8 half{h} rms(d)/rms {np.sqrt((d**2).mean()/(y**2).mean()):.3e}')
E
python3 -c "
import pathlib
for p in list(pathlib.Path('ab9').rglob('*.mrc'))+list(pathlib.Path('re2dump').rglob('*.mrc*')): p.unlink()"
echo BP9A_DONE
