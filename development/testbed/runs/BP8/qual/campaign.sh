#!/usr/bin/env bash
# H6 qualification of wp/BP8 (builds/BP8 @ 1ee13206 = v6 + BP8 v3 + FD1). Same binary: off = RELION_BP8=0,RELION_FD1=0.
# 1) L2 parity G3 RG3 RE2 L5 RL5 (2 reps off/on) + map rel-RMS  2) BG L3 off,on,on,off  3) TRPV5-50K repeat (bp8-50k-r2)  4) cleanup
set -uo pipefail; unset TMPDIR
T=/opt/relion-opt-tools/testbed; Q=$T/runs/BP8/qual; S=$T/src/wt/I56-int3/tests
OFF=RELION_BP8=0,RELION_FD1=0
[[ "$(cat $T/builds/BP8/source.sha)" == 1ee13206* ]] || { echo "builds/BP8 not at 1ee13206"; exit 1; }
mkdir -p $Q/parity $Q/l3
cp $T/runs/A7/parity/a2_runs.sh $T/runs/A7/parity/score.sh $T/runs/A7/parity/*.py $Q/parity/
cd $Q/parity
bash a2_runs.sh $PWD "G3 RG3 RE2 L5 RL5" 2 off@builds/BP8:$OFF on@builds/BP8
bash score.sh $PWD G3 RG3 RE2 L5 RL5 > score.md 2>&1
python3 - <<'E' > maps.md
import sys,glob,os,numpy as np; sys.path.insert(0,'/opt/relion-opt-tools/testbed/tools'); import mrc_np
rd=lambda f: mrc_np.read_mrc(f)[0].astype(np.float64)
def rr(a,b): x,y=rd(a),rd(b); return np.sqrt(((x-y)**2).mean()/(y**2).mean())
print('| regime | map | off1 vs off2 | on1 vs on2 | off1 vs on1 |'); print('|---|---|---|---|---|')
for R in 'G3 RG3 RE2 L5 RL5'.split():
    for f in sorted(glob.glob(f'{R}/off/rep1/**/*.mrc',recursive=True)):
        rel=os.path.relpath(f,f'{R}/off/rep1'); g=lambda a,r: f'{R}/{a}/rep{r}/{rel}'
        if not all(os.path.exists(g(a,r)) for a in ('off','on') for r in (1,2)): continue
        print(f'| {R} | {rel} | {rr(g("off",1),g("off",2)):.2e} | {rr(g("on",1),g("on",2)):.2e} | {rr(g("off",1),g("on",1)):.2e} |')
E
cat maps.md
python3 -c "
import pathlib
for p in pathlib.Path('$Q/parity').rglob('*.mrc'): p.unlink()"
echo PARITY_DONE
[[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline, abort"; exit 3; }
REF=$T/runs/I56/l3/j4off-r1/run; C=$Q/l3
[[ -f $C/summary.md ]] || echo "| run | updates | schedule | wall_s | fsc0143_A | fsc05_A | mean_fsc_60_120 | d0143 | d05 | dmean | gate 0.10 | strict |" > $C/summary.md
bash $S/i56_l3_layout.sh builds/BP8 $REF $C off-r1:4:$OFF
bash $S/i56_l3_layout.sh builds/BP8 $REF $C on-r1:4:RELION_STAGE_TIMERS=0
bash $S/i56_l3_layout.sh builds/BP8 $REF $C on-r2:4:RELION_STAGE_TIMERS=0
bash $S/i56_l3_layout.sh builds/BP8 $REF $C off-r2:4:$OFF
cat $C/summary.md
python3 -c "
import pathlib
for p in pathlib.Path('$C').rglob('run_it*.mrc'): p.unlink()"
echo L3_DONE
cd $T/runs/EMPIAR-10256 && NAME=bp8-50k-r2 BUILD=BP8 FIXTURE=TRPV5-50K SUBSET=subset50k bash baseline.sh | grep -a -E "WALL|EXIT|BASELINE_DONE"
python3 $T/tools/fsc_metrics.py --gate baseline-50k-r1/run bp8-50k-r2/run
python3 $T/tools/fsc_metrics.py --gate bp8-50k-r1/run bp8-50k-r2/run
bash $T/tools/clean_run.sh bp8-50k-r2 2>&1 | tail -1
echo QUAL_DONE
