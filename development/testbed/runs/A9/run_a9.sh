#!/bin/bash
# Build builds/A9 at the current wp/A9-ccgemm head, smoke-test the batched CC path on one L2 G3 --firstiter_cc run,
# and only then run seq_a9.sh.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/A9
bash $T/runs/X10/wp/build_wp.sh A9 > $O/build.out 2>&1; tail -1 $O/build.out
grep -q BUILD_OK $O/build.out || { echo "BUILD FAILED"; grep -m5 -i " error" $T/builds/A9/build.log; exit 1; }
d=$O/smoke; rm -rf $d; mkdir -p $d/tmp
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env LD_LIBRARY_PATH=/opt/cuda/current/lib64 EXTRA_FLAGS="--firstiter_cc" RELION_BIN=$T/builds/A9/bin \
    OUTDIR=$d/run TMPDIR=$d/tmp bash $T/gpu_lock.sh bash $T/fixtures/regimes/G3.sh > $d/regime.log 2>&1 )
echo "smoke: $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $d/regime.log | tr '\n' ' ') $(grep -a -m1 '^expectation  ' $d/regime.log) | $(grep -a '^A9_CC' $d/regime.log)"
grep -a -o "particles_batched=[0-9]* particles_v3_in_block=[0-9]* particles_full_fallback=[0-9]* particles_singleton_v3=[0-9]*" $d/regime.log
grep -a -q '^A9_CC groups=[1-9]' $d/regime.log && grep -a -q 'EXIT_CODE 0' $d/regime.log || { echo "SMOKE FAILED"; tail -5 $d/regime.log; exit 2; }
rm -rf $d/tmp; find $d -name '*.mrc*' -delete
bash $O/seq_a9.sh > $O/seq_a9.out 2>&1
echo "seq_a9 exit=$?"
