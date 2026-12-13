#!/bin/bash
# I49-S4 writer/seam check arm on the final wp/I49-s4 build (after s4.sh): recycled vs fresh image bytes (except the MRC time label)
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/I49/s4chk; B=I49c
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
bash $T/runs/X10/wp/build_wp.sh $B > $O/build.out 2>&1; tail -1 $O/build.out
grep -q BUILD_OK $O/build.out || { echo BUILD_FAILED; exit 2; }
D=$O/chk; rm -rf $D; mkdir -p $D
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env RELION_I49_SYMSEAM=2 RELION_I49_WRITERCHECK=1 RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 )
echo "chk $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log)"
echo "seam checks: $(grep -a -c '^I49_SYMSEAM_CHECK' $D/run.log), not identical: $(grep -a '^I49_SYMSEAM_CHECK' $D/run.log | grep -c 'identical=0')"
echo "writer checks: $(grep -a -c '^I49_WRITER_CHECK' $D/run.log), differing outside the label: $(grep -a '^I49_WRITER_CHECK' $D/run.log | grep -c 'identical_except_label=0')"
bash $T/tools/clean_run.sh $D > /dev/null
echo S4CHK_DONE
