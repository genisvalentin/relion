# Shared settings for ribosome (FIX-RIB-30K, box 360, 1.34 A/px) one-iteration regime replays (A3 on a larger box).
# Same contract as common.sh. Subset: fixtures/rib_sub1000.star = every 30th particle of the frozen 30k subset.
# Reference: final map of the frozen control runs/EMPIAR-10028/baseline-30k-r1 (3.80 A).
set -euo pipefail
PROJ=/opt/relion-opt-tools/testbed/datasets/EMPIAR-10028/30k
FIX=/opt/relion-opt-tools/testbed/fixtures
NTHREADS=${NTHREADS:-4}
# v2 since 2026-12-02 (v1 reference lost), see fixtures/rib_v2_PROVENANCE.md
REF=/opt/relion-opt-tools/testbed/fixtures/rib_ref_v2.mrc
mkdir -p "$OUTDIR"
cd "$PROJ"
COMMON="--i $FIX/rib_sub1000.star --ref $REF --o $OUTDIR/run --K 1 --iter 1 --tau2_fudge 1 \
 --ctf --norm --scale --particle_diameter 360 --zero_mask --flatten_solvent \
 --oversampling 1 --offset_range 5 --offset_step 2 --sym C1 \
 --gpu 0 --j $NTHREADS --pool 10 --preread_images --dont_combine_weights_via_disc --random_seed 1 --pad 1"
run_refine() {
  local EXE=${RELION_EXE:-relion_refine}
  echo "CMD: ${LAUNCH:-} $RELION_BIN/$EXE $COMMON $* ${EXTRA_FLAGS:-}"
  local t0=$(date +%s.%N)
  local rc=0
  ${LAUNCH:-} "$RELION_BIN/$EXE" $COMMON "$@" ${EXTRA_FLAGS:-} || rc=$?
  echo "WALL_SECONDS $(python3 -c "print(round($(date +%s.%N) - $t0, 3))")"
  echo "EXIT_CODE $rc"
  return $rc
}
