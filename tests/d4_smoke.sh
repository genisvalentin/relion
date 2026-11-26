#!/bin/bash
# D4 smoke: G3 one-iteration regime, builds/D4, arms off/on (A2_BATCH=0) + off2 (head-vs-head floor) + on with A2_BATCH=8
T=/opt/relion-opt-tools/testbed; S=$T/runs/D4/smoke
for arm in off:0: on:0:1 off2:0: on_a2:8:1; do
  IFS=: read name b tr <<< "$arm"; D=$S/$name; mkdir -p $D/tmp
  ( for v in ${!RELION_@}; do unset "$v"; done
    export RELION_A2_BATCH=$b; [ -n "$tr" ] && export RELION_D4_TRACE=$D/trace
    env | grep ^RELION_ > $D/env.txt
    RELION_BIN=$T/builds/D4/bin OUTDIR=$D/out TMPDIR=$D/tmp OPENBLAS_NUM_THREADS=1 LD_LIBRARY_PATH=/opt/cuda/current/lib64 bash $T/fixtures/regimes/G3.sh ) > $D/run.log 2>&1
  echo "$name $(grep -E 'EXIT_CODE|WALL' $D/run.log | tr '\n' ' ')"
done
