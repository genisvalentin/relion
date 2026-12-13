#!/bin/bash
# X10 work packages, session 1 (2026-12-04): build I38S1; H8 step-1 A/B on FIX-BG-L3 (builds/H8, env arms, ABCD-DCBA);
# one nsys census of the H8 "both" arm; I38-S1 falsifier = TRPV5 order-6 replay (it18 from it017) under nsys, off vs on.
set -u
T=/opt/relion-opt-tools/testbed; W=$T/runs/X10/wp
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
bash $W/build_wp.sh I38S1 > $W/build_I38S1.out 2>&1; tail -1 $W/build_I38S1.out
(cd $T/builds/H8 && sha256sum -c --quiet executables.sha256) || exit 4
B=$T/builds/H8/bin
run_arm() { # name, env...
  local name=$1; shift; local O=$W/h8/$name
  mkdir -p $O; echo "$*" > $O/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$B OUTDIR=$O/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $O/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $O/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name: $(grep -a WALL_SECONDS $O/run.log) $(grep -a EXIT_CODE $O/run.log) $(grep -a 'Final resolution' $O/run.log | sed 's/.*is: //') iters=$(ls $O/run | grep -c '_half1_model.star')"
  bash $T/tools/clean_run.sh $O > /dev/null
}
run_arm off-1
run_arm lazy-1   RELION_H8_LAZY=1
run_arm both-1   RELION_H8_LAZY=1 RELION_H8_NO_TRIM=1
run_arm notrim-1 RELION_H8_NO_TRIM=1
run_arm notrim-2 RELION_H8_NO_TRIM=1
run_arm both-2   RELION_H8_LAZY=1 RELION_H8_NO_TRIM=1
run_arm lazy-2   RELION_H8_LAZY=1
run_arm off-2
mkdir -p $W/h8/both-nsys/tmp
run_arm both-nsys RELION_H8_LAZY=1 RELION_H8_NO_TRIM=1 TMPDIR=$W/h8/both-nsys/tmp "RANK_WRAPPER=/opt/cuda/current/bin/nsys profile -t cuda -s none --cpuctxsw=none -o $W/h8/both-nsys/prof_%q{OMPI_COMM_WORLD_RANK} -f true"
for r in $W/h8/both-nsys/prof_*.nsys-rep; do b=${r%.nsys-rep}
  /opt/cuda/current/bin/nsys stats -q --report cuda_api_sum,cuda_gpu_kern_sum --format csv -o $b $r > /dev/null 2>&1; done
cd $T/runs/TRPV5P
FINAL=0 CKPT=17 bash replay.sh $W/i38/o6-off I38S1 nsys
FINAL=0 CKPT=17 bash replay.sh $W/i38/o6-on  I38S1 nsys RELION_I38_TEX2=1
echo SEQ1_DONE
