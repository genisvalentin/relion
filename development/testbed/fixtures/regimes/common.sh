# Shared settings for L2 regime replays. Sourced by regime scripts.
# Inputs: RELION_BIN (dir with relion_refine), OUTDIR (output dir). Optional: SUBSET (default sub1000), NTHREADS (default 4), EXTRA_FLAGS.
set -euo pipefail
PROJ=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
FIX=/opt/relion-opt-tools/testbed/fixtures
SUBSET=${SUBSET:-sub1000}
NTHREADS=${NTHREADS:-4}   # jsweep2 (20 CPUs): j4 near-optimal; j8+ no gain
REF=$PROJ/Refine3D/job019/run_class001.mrc
mkdir -p "$OUTDIR"
cd "$PROJ"   # particle image paths in the STAR file are relative to the project directory
COMMON="--i $FIX/$SUBSET.star --ref $REF --o $OUTDIR/run --K 1 --iter 1 --tau2_fudge 1 \
 --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent \
 --oversampling 1 --offset_range 5 --offset_step 2 --sym C1 \
 --gpu 0 --j $NTHREADS --pool 10 --preread_images --dont_combine_weights_via_disc --random_seed 1 --pad 1"
run_refine() {
  local EXE=${RELION_EXE:-relion_refine}   # set RELION_EXE=relion_refine_mpi and LAUNCH="mpirun --allow-run-as-root -n 3" for MPI
  echo "CMD: ${LAUNCH:-} $RELION_BIN/$EXE $COMMON $* ${EXTRA_FLAGS:-}"
  local t0=$(date +%s.%N)
  local rc=0
  ${LAUNCH:-} "$RELION_BIN/$EXE" $COMMON "$@" ${EXTRA_FLAGS:-} || rc=$?
  echo "WALL_SECONDS $(python3 -c "print(round($(date +%s.%N) - $t0, 3))")"
  echo "EXIT_CODE $rc"
  return $rc
}
