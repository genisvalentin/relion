#!/bin/bash
# D4 ladder L2 verification runs (G2 regime: healpix 2, oversampling 1, 1 iteration, sub200, 1 thread, A2 batch default).
#   nat_m2 : builds/D4M2, no env                       } (a) switch unset == D4M2
#   nat_l  : builds/D4L,  no env                       }
#   s3, s4 : builds/D4L, LADDER=1 TEST_STAGE=3|4, dump } (b) geometry, (c) leaves
#   s4nb   : as s4 with RELION_A2_BATCH=0 (non-batched E-step path)
#   ref2, ref3 : builds/D4L, REF_OVERSAMPLING=2|3 (native pass 2 unpruned at finer orientation oversampling), dump
# Each run takes both locks. Usage: ver_l2.sh [arm ...] (default: all)
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/D4/ladder/l2
ARMS=${*:-nat_m2 nat_l s3 s4 s4nb ref2 ref3}
for a in $ARMS; do
  B=builds/D4L; env=""
  case $a in
    nat_m2) B=builds/D4M2 ;;
    nat_l)  ;;
    s3)   env="RELION_D4_LADDER=1 RELION_D4_LADDER_TEST_STAGE=3" ;;
    s4)   env="RELION_D4_LADDER=1 RELION_D4_LADDER_TEST_STAGE=4" ;;
    s4nb) env="RELION_D4_LADDER=1 RELION_D4_LADDER_TEST_STAGE=4 RELION_A2_BATCH=0" ;;
    ref2) env="RELION_D4_LADDER_REF_OVERSAMPLING=2" ;;
    ref3) env="RELION_D4_LADDER_REF_OVERSAMPLING=3" ;;
    *) echo "bad arm $a"; exit 1 ;;
  esac
  D=$O/$a; [[ -e $D ]] && { echo "$D exists, skip"; continue; }
  mkdir -p $D/dump; (cd $T/$B && sha256sum -c executables.sha256) > $D/exe_check.txt
  [[ $a == nat_* ]] || env="$env RELION_D4_LADDER_DUMP=$D/dump RELION_D4_LADDER_DUMP_N=3"
  echo "$env" > $D/env.txt
  unset GPU_LOCK_ALLOW_BUSY
  flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env -u GPU_LOCK_ALLOW_BUSY $env \
     RELION_BIN=$T/$B/bin OUTDIR=$D/out SUBSET=../runs/D4/mover/inputs/sub200_all NTHREADS=1 \
     LD_LIBRARY_PATH=/opt/cuda/current/lib64 bash $T/fixtures/regimes/G2.sh > $D/run.log 2>&1
  echo "$a: $(grep -E 'EXIT_CODE|WALL_SECONDS' $D/run.log | tr '\n' ' ') dumps=$(ls $D/dump | wc -l)"
done
