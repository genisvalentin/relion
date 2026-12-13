#!/bin/bash
# X10 session 5: qualify the combined default path opt/int4 (H8 lazy reclaim + I38-S1 packed fetch, both default on)
#  - FIX-BG-L3: warm-up, then base(BP8) / int4 / int4 / base (balanced), maps kept for the FSC gates;
#  - FIX-TRPV5-50K order-6 replay (it18 from it017), untraced: base / int4 / int4 / base;
#  - FIX-TRPV5-50K final joined iteration replay (from it018), untraced: base / int4 (screen).
set -u
T=/opt/relion-opt-tools/testbed; W=$T/runs/X10/wp; O=$W/int4
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
bash $W/build_wp.sh INT4 > $W/build_INT4.out 2>&1; tail -1 $W/build_INT4.out
for b in BP8 INT4; do (cd $T/builds/$b && sha256sum -c --quiet executables.sha256) || exit 4; done
run_arm() { # name build env...
  local name=$1 build=$2; shift 2; local D=$O/bg/$name
  mkdir -p $D; echo "$build $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$build/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "bg $name: $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) $(grep -a 'Final resolution' $D/run.log | sed 's/.*is: //') iters=$(ls $D/run | grep -c '_half1_model.star')"
  bash $T/tools/clean_run.sh $D > /dev/null
}
run_arm warm   BP8
run_arm base-1 BP8
run_arm int4-1 INT4
run_arm int4-2 INT4
run_arm base-2 BP8
cd $T/runs/TRPV5P
for a in base-1:BP8 int4-1:INT4 int4-2:INT4 base-2:BP8; do
  n=${a%%:*}; b=${a##*:}
  echo -n "o6 $n: "; FINAL=0 CKPT=17 bash replay.sh $O/o6/$n $b plain
done
for a in base-1:BP8 int4-1:INT4; do
  n=${a%%:*}; b=${a##*:}
  echo -n "fin $n: "; FINAL=1 CKPT=18 bash replay.sh $O/fin/$n $b plain
done
echo SEQ5_DONE
