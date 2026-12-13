#!/usr/bin/env bash
# H6 profile on FIX-TRPV5-50K v6: regular order-6 iteration (it18 from it017) and final joined iteration (from it018),
# each plain, with stage timers and under nsys. Every replay deletes its maps at the end.
cd /opt/relion-opt-tools/testbed/runs/TRPV5P
for m in plain timers nsys; do
  FINAL=0 CKPT=17 bash replay.sh prof/o6-$m INTB $m
  FINAL=1 CKPT=18 bash replay.sh prof/fin-$m INTB $m
done
echo PROF1_DONE
