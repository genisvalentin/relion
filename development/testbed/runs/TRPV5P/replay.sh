#!/usr/bin/env bash
# Replay ONE iteration of the FIX-TRPV5-50K trunk from checkpoint CKPT (env, default = last). FINAL=1 (default) replays the
# final joined iteration (RELION_TEST_REPLAY_FINAL=1); FINAL=0 replays the next regular iteration (--iter CKPT+1).
# Usage: replay.sh OUTDIR BUILD MODE [ENV...]   MODE = plain | timers | nsys
# Deletes every map written by the replay at the end (keeps logs, STARs, nsys stats CSVs).
set -uo pipefail
T=/opt/relion-opt-tools/testbed; O=$(realpath -m $1); B=$T/builds/$2; MODE=$3; shift 3
TR=${TRUNK:-$T/runs/EMPIAR-10256/baseline-50k-r1}; CK=$(ls $TR/run/run_it0*_optimiser.star | sort | tail -1); [[ -n "${CKPT:-}" ]] && CK=$TR/run/run_it$(printf %03d $CKPT)_optimiser.star
IT=$(basename $CK | sed "s/run_it0*\([0-9]*\)_.*/\1/")
DS=$T/datasets/EMPIAR-10256; NS=/opt/cuda/current/bin/nsys
[[ -e $O ]] && { echo "$O exists"; exit 2; }
[[ "$(cat /sys/class/power_supply/AC/online)" == 1 ]] || { echo "AC offline"; exit 3; }
mkdir -p $O; cp $B/source.sha $O/; echo "$CK $MODE pad=${PAD:-1} $*" > $O/arm.txt
if [[ ${FINAL:-1} == 1 ]]; then E="RELION_TEST_REPLAY_FINAL=1 $*"; XI=""; else E="$*"; XI="--auto_iter_max $((IT+1))"; fi; W=""
[[ $MODE == timers ]] && E="$E RELION_STAGE_TIMERS=1"
[[ $MODE == nsys ]] && { mkdir -p $O/tmp; E="$E TMPDIR=$O/tmp"; } && W="$NS profile -t cuda -s none --cpuctxsw=none -o $O/prof_%q{OMPI_COMM_WORLD_RANK} -f true"
( for v in ${!RELION_@}; do unset "$v"; done; unset GPU_LOCK_ALLOW_BUSY
  cd $DS
  flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env $E LD_LIBRARY_PATH=/opt/cuda/current/lib64 OPENBLAS_NUM_THREADS=1 \
    bash -c "bash $T/tools/runmon.sh $O/runmon.csv \$\$ & m=\$!; t0=\$(date +%s.%N); \
      mpirun --allow-run-as-root ${MPI_EXTRA:-} -n 3 $W $B/bin/relion_refine_mpi --continue $CK --o $O/run $XI \
        --dont_combine_weights_via_disc --pool 30 --pad ${PAD:-1} --j 4 --gpu 0; rc=\$?; \
      echo WALL_SECONDS \$(python3 -c \"print(round(\$(date +%s.%N)-\$t0,1))\"); echo EXIT_CODE \$rc; kill \$m; exit \$rc" ) > $O/run.log 2>&1
grep -a -E 'WALL_SECONDS|EXIT_CODE' $O/run.log | tr '\n' ' '; echo
if [[ $MODE == nsys ]]; then
  for r in $O/prof_*.nsys-rep; do b=${r%.nsys-rep}
    $NS stats -q --report cuda_gpu_kern_sum,cuda_gpu_mem_time_sum,cuda_api_sum --format csv -o $b $r > /dev/null 2>&1
    rm -f $b.sqlite; done
fi
[[ -n "${KEEP:-}" ]] || python3 -c "
import pathlib
for p in pathlib.Path('$O').rglob('*'):
    if p.is_file() and (p.suffix in ('.mrc', '.bild', '.qdstrm', '.sqlite') or p.name.startswith('run_it')): p.unlink()"
rm -rf $O/tmp
