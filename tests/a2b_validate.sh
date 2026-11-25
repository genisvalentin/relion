#!/usr/bin/env bash
# A2b validation campaign (review fixes). Usage: a2b_validate.sh PHASE...   (outputs under runs/A2b/<phase>)
#   parity  : B=8 / B=0 (A2b) vs builds/INT3 on G3 G2 L4 L5, 2 reps (column compare + compare_runs)
#   chunk   : projection build in 1000-orientation launches vs default (content hash must match)
#   tails   : short final assignments (MPI n=3 j1/j4, serial j4) at B=8 + head, and the pre-fix build on one case
#   classes : --K 2 / --K 3 (random seed class) and STAR refs with 2/3 active classes, B=8 / B=0 / control
#   mem     : constrained allocator (MPI n=3, --free_gpu_memory) with B=8 under several keep-free settings
#   timing  : G3 / RG3 E-step, head vs A2b B=8 (rescoring on/off) vs pre-fix A2 B=8, 3 interleaved reps
set -euo pipefail
T=/opt/relion-opt-tools/testbed
W=$T/src/wt/A2/tests
O=$T/runs/A2b
IN=../runs/A2b/inputs   # SUBSET is relative to fixtures/
RUN=$W/a2_runs.sh
for ph in "$@"; do case $ph in
parity)
  bash $RUN $O/parity "G3 G2 L4 L5" 2 head@builds/INT3 b8@builds/A2b:RELION_A2_BATCH=8 b0@builds/A2b ;;
chunk)
  bash $RUN $O/chunk "G3" 1 b8@builds/A2b:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1 b8c1000@builds/A2b:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1,RELION_A2_PROJ_CHUNK=1000 ;;
tails)
  for n in 991 997 998 999; do MPI=1 NTHREADS=1 SUBSET=$IN/sub$n bash $RUN $O/tails/mpi_j1_sub$n "G3" 1 head@builds/INT3 b8@builds/A2b:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1; done
  for n in 961 967 968 969; do MPI=1 SUBSET=$IN/sub$n bash $RUN $O/tails/mpi_j4_sub$n "G3" 1 head@builds/INT3 b8@builds/A2b:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1; done
  for n in 961 969; do SUBSET=$IN/sub$n bash $RUN $O/tails/serial_j4_sub$n "G3" 1 head@builds/INT3 b8@builds/A2b:RELION_A2_BATCH=8; done
  # pre-fix build (948398e6) on a tail it cannot take (n=7 < B=8, j1 MPI)
  MPI=1 NTHREADS=1 SUBSET=$IN/sub997 bash $RUN $O/tails/prefix_mpi_j1_sub997 "G3" 1 a2old@builds/A2:RELION_A2_BATCH=8 || true ;;
classes)
  for k in 2 3; do
    EXTRA_FLAGS="--K $k" bash $RUN $O/classes/seedK$k "G3" 1 head@builds/INT3 b8@builds/A2b:RELION_A2_BATCH=8 b0@builds/A2b
    # control: builds/I57 (opt/int3 + the 16 B stride fix); builds/INT3 faults (misaligned address) with 2+ active classes
    A2_REF_STAR=$O/inputs/refs_K$k.star bash $RUN $O/classes/refK$k "$W/regimes/G3ref.sh" 1 i57@builds/I57 b8@builds/A2b:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1 b0@builds/A2b
  done ;;
mem)
  # per-follower allocator ~1.2 GB: projection matrix (823 MB) only fits with a small keep-free; staging is squeezed
  MPI=1 EXTRA_FLAGS="--free_gpu_memory ${A2B_FREE_MB:-1900}" bash $RUN $O/mem "G3" 1 \
    head@builds/INT3 \
    b8@builds/A2b:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1 \
    b8kf16@builds/A2b:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1,RELION_A2_KEEP_FREE_MB=16 \
    b8kf16s@builds/A2b:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1,RELION_A2_KEEP_FREE_MB=16,RELION_A2_STAGE_KEEP_FREE_MB=${A2B_STAGE_MB:-300} \
    b8split@builds/A2b:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1,RELION_A2_STAGE_KEEP_FREE_MB=100000 ;;
sanitize)
  # Compute Sanitizer memcheck (sub200, --j 1: at --j 4 both builds/INT3 and A2b stall at the first expectation under the
  # sanitizer, so the multi-threaded runs are not sanitizer-checkable here)
  S=$W/a2b_sanitize.sh; export A2B_SAN_TIMEOUT=900
  bash $S $O/sanitize b8_j1 builds/A2b 1 RELION_A2_BATCH=8 RELION_A2_PROJ_CHUNK=1000
  bash $S $O/sanitize b8cap1_j1 builds/A2b 1 RELION_A2_BATCH=8 RELION_A2_RESCORE_CAP=1
  A2B_SAN_REGIME=G2 bash $S $O/sanitize G2_b8_j1 builds/A2b 1 RELION_A2_BATCH=8
  A2_REF_STAR=$O/inputs/refs_K3.star A2B_SAN_REGIME=$W/regimes/G3ref.sh bash $S $O/sanitize refK3_b8_j1 builds/A2b 1 RELION_A2_BATCH=8 ;;
rescore)
  # rescoring statistics and its two extreme modes: off (pure expanded form), all entries rescored (direct form through
  # the overflow path), and a 1-entry list (overflow path for most members)
  bash $RUN $O/rescore "G3 RG3" 1 head@builds/INT3 b8@builds/A2b:RELION_A2_BATCH=8 b8off@builds/A2b:RELION_A2_BATCH=8,RELION_A2_RESCORE=0 \
    b8all@builds/A2b:RELION_A2_BATCH=8,RELION_A2_RESCORE_WINDOW=1e30 b8cap1@builds/A2b:RELION_A2_BATCH=8,RELION_A2_RESCORE_CAP=1 ;;
diag)
  # allocator diagnostics build (DEBUG_CUDA leak check after every expectation + CustomAllocMemGuards guard bytes)
  bash $RUN $O/diag "G3" 1 b8@builds/A2b-diag:RELION_A2_BATCH=8,RELION_A2_VERBOSE=1 b0@builds/A2b-diag
  MPI=1 bash $RUN $O/diag_mpi "G3" 1 b8@builds/A2b-diag:RELION_A2_BATCH=8 ;;
off)
  # A2 compiled out: RELION_A2_BATCH=8 must be inert (no A2_STATS, block size 1)
  bash $RUN $O/off "G3" 1 b8@builds/A2b-off:RELION_A2_BATCH=8 ;;
cc)
  # firstiter_cc then --continue with --oversampling 0: every arm must reject iteration 2 like production
  bash $RUN $O/cc "$W/regimes/G3cc_continue.sh" 1 head@builds/INT3 b8@builds/A2b:RELION_A2_BATCH=8 a2old@builds/A2:RELION_A2_BATCH=8 ;;
timing)
  bash $RUN $O/timing "G3 RG3" 3 head@builds/INT3 b8@builds/A2b:RELION_A2_BATCH=8 b8nr@builds/A2b:RELION_A2_BATCH=8,RELION_A2_RESCORE=0 a2old@builds/A2:RELION_A2_BATCH=8 ;;
*) echo "unknown phase $ph" >&2; exit 2 ;;
esac; done
