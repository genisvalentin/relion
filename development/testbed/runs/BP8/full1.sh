#!/usr/bin/env bash
# Full FIX-TRPV5-50K run on BP8 v3 + FD1 v1 (defaults) vs v6 baseline-50k-r1; FSC gate; cleanup
T=/opt/relion-opt-tools/testbed; cd $T/runs/BP8
bash build.sh > build8.out 2>&1 || { grep -B2 -A6 " error" $T/builds/BP8/build.log | head; exit 1; }; tail -1 build8.out
cd $T/runs/EMPIAR-10256 && NAME=bp8-50k-r1 BUILD=BP8 FIXTURE=TRPV5-50K SUBSET=subset50k bash baseline.sh
python3 $T/tools/fsc_metrics.py --gate baseline-50k-r1/run bp8-50k-r1/run
bash $T/tools/clean_run.sh bp8-50k-r1 $T/runs/BP8/ab4 $T/runs/BP8/ab5 $T/runs/BP8/ab6 $T/runs/BP8/ab7 $T/runs/BP8/p2 $T/runs/BP8/p3 2>&1 | tail -2
echo FULL1_DONE
