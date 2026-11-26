#!/bin/bash
# RIB page-cache A/B: native --continue from pass3c/rib/trunk it003 (builds/D4P3g), stop after it007; cold = fadvise DONTNEED, warm = full read first.
set -u
T=/opt/relion-opt-tools/testbed; H=$(pwd); DS=$T/datasets/EMPIAR-10028/30k; STK=$DS/subset.mrcs
CKPT=$T/runs/D4/pass3c/rib/trunk/run/run_it003_optimiser.star; B=$T/builds/D4P3g
for arm in cold-1 warm-1 warm-2 cold-2; do
  D=$H/$arm; mkdir -p $D/run $D/tmp
  ( cd $B && sha256sum -c executables.sha256 ) > $D/exe_check.txt
  flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh bash -c "
    python3 $H/cache_ctl.py ${arm%-*} $STK; python3 $H/mincore.py $STK > $D/resident_before.txt
    cd $DS; for v in \${!RELION_@}; do unset \$v; done
    ( while sleep 15; do echo \"\$(date +%s) \$(python3 $H/mincore.py $STK)\"; done ) > $D/resident_samples.txt 2>&1 & MON=\$!
    t0=\$(date +%s.%N)
    TMPDIR=$D/tmp OPENBLAS_NUM_THREADS=1 LD_LIBRARY_PATH=/opt/cuda/current/lib64 setsid mpirun --allow-run-as-root -n 3 $B/bin/relion_refine_mpi --continue $CKPT --o $D/run/run --dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0 > $D/run.log 2>&1 & P=\$!
    while ! [ -f $D/run/run_it007_optimiser.star ] && kill -0 \$P 2>/dev/null; do sleep 2; done
    echo WALL_TO_IT007 \$(python3 -c \"print(round(\$(date +%s.%N)-\$t0,1))\") >> $D/run.log
    kill -TERM -\$P 2>/dev/null; sleep 5; kill -KILL -\$P 2>/dev/null; pkill -f \"relion_refine_mpi --continue $CKPT --o $D/\" ; kill \$MON
    while nvidia-smi --query-compute-apps=pid --format=csv,noheader | grep -q .; do sleep 2; done"
  python3 - $D <<'P'
import sys, os, glob, re
d = sys.argv[1]; t = {int(re.search(r'_it(\d{3})_', f).group(1)): os.path.getmtime(f) for f in glob.glob(d + '/run/run_it00[3-7]_optimiser.star')}
w = [round(t[i] - t[i-1], 1) for i in range(5, 8) if i in t and i-1 in t]
print(os.path.basename(d), 'per-update wall it5..7:', w, open(d + '/resident_before.txt').read().strip())
P
done
