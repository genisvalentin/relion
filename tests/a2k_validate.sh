#!/usr/bin/env bash
# A2 slice 2a (K compaction) validation. Usage: a2k_validate.sh PHASE...   (outputs under runs/A2k/<phase>)
#   kcheck  : A2k with RELION_A2_KCHECK=1 on G3 G2 RG3 (+ STAR K=3): kept counts, dropped-nonzero must be 0
#   dump    : batched coarse diff2 dumps, A2k KCOMPACT=0 (slice-1 layout) vs 1, plus all-entries direct-form reference
#   parity  : A2c vs A2k at default B=8, G3 G2 RG3 L4 L5, 2 reps each (floor = A2c r1 vs r2)
#   classes : STAR refs with 2/3 active classes (tests/regimes/G3ref.sh), A2c vs A2k
#   tails   : MPI n=3 short final assignments (j1 sub997/sub999, j4 sub967), A2c vs A2k
#   mem     : MPI n=3 --free_gpu_memory 1900, A2c vs A2k, default and KEEP_FREE_MB=16
#   timing  : G3 RG3 E-step + WALL, A2c vs A2k, 3 interleaved reps
#   nsys    : one nsys run per arm on G3 RG3 (kernel times)
set -euo pipefail
T=/opt/relion-opt-tools/testbed
W=$T/src/wt/A2k/tests
O=$T/runs/A2k
IN=../runs/A2b/inputs   # SUBSET is relative to fixtures/
RUN=$W/a2_runs.sh
for ph in "$@"; do case $ph in
kcheck)
  bash $RUN $O/kcheck "G3 G2 RG3" 1 k1@builds/A2k:RELION_A2_KCHECK=1,RELION_A2_VERBOSE=1
  A2_REF_STAR=$O/../A2b/inputs/refs_K3.star bash $RUN $O/kcheck "$W/regimes/G3ref.sh" 1 k1@builds/A2k:RELION_A2_KCHECK=1,RELION_A2_VERBOSE=1 ;;
dump)
  for R in G3 RG3; do
    for a in k0 k1 ref; do mkdir -p $O/dump/d/$R/$a; done
    bash $RUN $O/dump "$R" 1 \
      k0@builds/A2k:RELION_A2_KCOMPACT=0,RELION_A2_DUMP_DIR=$O/dump/d/$R/k0,RELION_A2_DUMP_MAX=${A2K_DUMP_MAX:-160},RELION_A2_VERBOSE=1 \
      k1@builds/A2k:RELION_A2_DUMP_DIR=$O/dump/d/$R/k1,RELION_A2_DUMP_MAX=${A2K_DUMP_MAX:-160},RELION_A2_VERBOSE=1 \
      ref@builds/A2k:RELION_A2_RESCORE_WINDOW=1e30,RELION_A2_DUMP_DIR=$O/dump/d/$R/ref,RELION_A2_DUMP_MAX=${A2K_DUMP_MAX:-160}
  done ;;
parity)
  bash $RUN $O/parity "G3 G2 RG3 L4 L5" 2 a2c@builds/A2c a2k@builds/A2k ;;
classes)
  for k in 2 3; do
    A2_REF_STAR=$O/../A2b/inputs/refs_K$k.star bash $RUN $O/classes/refK$k "$W/regimes/G3ref.sh" 1 a2c@builds/A2c:RELION_A2_VERBOSE=1 a2k@builds/A2k:RELION_A2_VERBOSE=1
  done ;;
tails)
  for n in 997 999; do MPI=1 NTHREADS=1 SUBSET=$IN/sub$n bash $RUN $O/tails/mpi_j1_sub$n "G3" 1 a2c@builds/A2c a2k@builds/A2k:RELION_A2_VERBOSE=1; done
  MPI=1 SUBSET=$IN/sub967 bash $RUN $O/tails/mpi_j4_sub967 "G3" 1 a2c@builds/A2c a2k@builds/A2k:RELION_A2_VERBOSE=1 ;;
mem)
  MPI=1 EXTRA_FLAGS="--free_gpu_memory ${A2B_FREE_MB:-1900}" bash $RUN $O/mem "G3" 1 \
    a2c@builds/A2c:RELION_A2_VERBOSE=1 a2k@builds/A2k:RELION_A2_VERBOSE=1 \
    a2ckf16@builds/A2c:RELION_A2_VERBOSE=1,RELION_A2_KEEP_FREE_MB=16 a2kkf16@builds/A2k:RELION_A2_VERBOSE=1,RELION_A2_KEEP_FREE_MB=16 ;;
timing)
  bash $RUN $O/timing "G3 RG3" 3 a2c@builds/A2c a2k@builds/A2k ;;
nsys)
  for a in A2c A2k; do for R in G3 RG3; do
    d=$O/nsys/$R/$a; mkdir -p $d/tmp
    ( unset GPU_LOCK_ALLOW_BUSY; for v in ${!RELION_@}; do unset "$v"; done
      export LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 RELION_BIN=$T/builds/$a/bin TMPDIR=$d/tmp OUTDIR=$d/run
      export LAUNCH="/opt/cuda/current/bin/nsys profile -t cuda -s none --cpuctxsw=none -o $d/prof -f true"
      flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh bash $T/fixtures/regimes/$R.sh > $d/regime.log 2>&1 )
    find $d -name '*.mrc*' -delete; rm -rf $d/tmp
  done; done ;;
*) echo "unknown phase $ph" >&2; exit 2 ;;
esac; done
