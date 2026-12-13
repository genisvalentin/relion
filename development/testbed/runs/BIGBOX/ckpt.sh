#!/usr/bin/env bash
# FIX-RIB-30K on the head (builds/INTA = opt/int3 717ec458) to obtain a checkpoint before the final (joined, full-box)
# iteration. Keeps only the last iteration's half maps (needed for --continue); deletes all other run_it*.mrc.
set -uo pipefail
T=/opt/relion-opt-tools/testbed; D=$T/runs/BIGBOX/trunk
[[ -e $D ]] && { echo "$D exists"; exit 2; }
[[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline"; exit 3; }
mkdir -p $D; cp $T/builds/INTA/source.sha $D/
( for v in ${!RELION_@}; do unset "$v"; done; unset GPU_LOCK_ALLOW_BUSY
  flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env RELION_BIN=$T/builds/INTA/bin OUTDIR=$D/run \
    LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 bash -c "bash $T/tools/runmon.sh $D/runmon.csv \$\$ & m=\$!; bash $T/fixtures/RIB30K.sh; rc=\$?; kill \$m; exit \$rc" ) > $D/run.log 2>&1
grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/run.log
python3 - <<E
import pathlib,re
d=pathlib.Path('$D/run'); its=sorted({int(m.group(1)) for p in d.glob('run_it*_optimiser.star') for m in [re.match(r'run_it(\d+)_',p.name)]})
last=its[-1]; keep={f'run_it{last:03d}_half1_class001.mrc',f'run_it{last:03d}_half2_class001.mrc'}
n=0
for p in d.glob('run_it*.mrc'):
    if p.name not in keep: p.unlink(); n+=1
print('last checkpoint it', last, 'kept', sorted(keep), 'deleted', n)
E
echo CKPT_DONE
