#!/bin/bash
# L2b re-check after the d0c064d2 stage>=6 fix: GO arms g_s4f (fast-enum parity vs D4L l_s4) and g_s5..g_s8 (global ladder stage N).
# D4 global-only ladder L2 verification (builds/D4G vs builds/D4L): l_s3/l_s4 == g_s3f/g_s4f == g_s4 bitwise (fast child enumeration parity); g_s6 = 6 passes, self-test line, counters.
# Base: D4 ladder L2 verification runs (G2 regime: healpix 2, oversampling 1, 1 iteration, sub200, 1 thread, A2 batch default).
#   nat_m2 : builds/D4M2, no env                       } (a) switch unset == D4M2
#   nat_l  : builds/D4L,  no env                       }
#   s3, s4 : builds/D4L, LADDER=1 TEST_STAGE=3|4, dump } (b) geometry, (c) leaves
#   s4nb   : as s4 with RELION_A2_BATCH=0 (non-batched E-step path)
#   ref2, ref3 : builds/D4L, REF_OVERSAMPLING=2|3 (native pass 2 unpruned at finer orientation oversampling), dump
# Each run takes both locks. Usage: ver_l2.sh [arm ...] (default: all)
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/D4/global/l2b
ARMS=${*:-g_s4f g_s5 g_s6 g_s7 g_s8}
for a in $ARMS; do
  B=builds/D4G; env=""
  case $a in
    l_s3)  B=builds/D4L; env="RELION_D4_LADDER=1 RELION_D4_LADDER_TEST_STAGE=3" ;;
    l_s4)  B=builds/D4L; env="RELION_D4_LADDER=1 RELION_D4_LADDER_TEST_STAGE=4" ;;
    g_s3f) env="RELION_D4_LADDER=1 RELION_D4_LADDER_TEST_STAGE=3 RELION_D4_LADDER_FAST_ENUM=1" ;;
    g_s4f) env="RELION_D4_LADDER=1 RELION_D4_LADDER_TEST_STAGE=4 RELION_D4_LADDER_FAST_ENUM=1" ;;
    g_s4)  env="RELION_D4_LADDER=1 RELION_D4_LADDER_TEST_STAGE=4" ;;
    g_s5)  env="RELION_D4_LADDER_GLOBAL=1 RELION_D4_LADDER_TEST_STAGE=5" ;;
    g_s6)  env="RELION_D4_LADDER_GLOBAL=1 RELION_D4_LADDER_TEST_STAGE=6" ;;
    g_s7)  env="RELION_D4_LADDER_GLOBAL=1 RELION_D4_LADDER_TEST_STAGE=7" ;;
    g_s8)  env="RELION_D4_LADDER_GLOBAL=1 RELION_D4_LADDER_TEST_STAGE=8" ;;
    *) echo "bad arm $a"; exit 1 ;;
  esac
  D=$O/$a; [[ -e $D ]] && { echo "$D exists, skip"; continue; }
  mkdir -p $D/dump; (cd $T/$B && sha256sum -c executables.sha256) > $D/exe_check.txt
    echo "$env" > $D/env.txt
  unset GPU_LOCK_ALLOW_BUSY
  flock /tmp/relion-opt-build-or-bench.lock $T/gpu_lock.sh env -u GPU_LOCK_ALLOW_BUSY $env \
     RELION_BIN=$T/$B/bin OUTDIR=$D/out SUBSET=../runs/D4/mover/inputs/sub200_all NTHREADS=1 \
     LD_LIBRARY_PATH=/opt/cuda/current/lib64 bash $T/fixtures/regimes/G2.sh > $D/run.log 2>&1
  echo "$a: $(grep -E 'EXIT_CODE|WALL_SECONDS' $D/run.log | tr '\n' ' ') dumps=$(ls $D/dump | wc -l)"
done
