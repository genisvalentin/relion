#!/usr/bin/env bash
# ncu sample of the order-6 iteration (it18 from it017 of the 50K trunk), v6 INTB
set -uo pipefail
T=/opt/relion-opt-tools/testbed; O=$T/runs/TRPV5P/prof/ncu-${NCU_TAG:-bp}; B=$T/builds/${BUILD:-INTB}
TR=$T/runs/EMPIAR-10256/baseline-50k-r1; CK=$TR/run/run_it017_optimiser.star
rm -rf $O; mkdir -p $O/tmp
( for v in ${!RELION_@}; do unset "$v"; done
  cd $T/datasets/EMPIAR-10256
  flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env TMPDIR=$O/tmp NCU_OUT=$O/rep LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 \
    mpirun --allow-run-as-root -n 3 -x NCU_OUT -x NCU_K -x NCU_SKIP -x NCU_N $T/runs/TRPV5P/ncu_wrap.sh $B/bin/relion_refine_mpi --continue $CK --o $O/run --auto_iter_max 18 \
      --dont_combine_weights_via_disc --pool 30 --pad 1 --j 4 --gpu 0 ) > $O/run.log 2>&1
echo EXIT $?
/opt/cuda/current/bin/ncu -i $O/rep.ncu-rep --page details --csv > $O/details.csv 2>/dev/null
python3 - $O <<'E'
import sys,pathlib; [p.unlink() for p in pathlib.Path(sys.argv[1]).rglob('*') if p.is_file() and (p.suffix=='.mrc' or p.name.startswith('run_it'))]
E
rm -rf $O/tmp; echo NCU_DONE
