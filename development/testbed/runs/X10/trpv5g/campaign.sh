#!/bin/bash
# X10 diagnostic: FIX-TRPV5-50K iterations 1-3 (CC it1, broad it2, order-2 it3) on v7 head builds/BP8. NOT scored timing.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/X10/trpv5g; B=$T/builds/BP8/bin
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
cd $T
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock -x 8
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/BP8 && sha256sum -c executables.sha256) || exit 4
cat $T/datasets/EMPIAR-10256/subset50k.mrcs > /dev/null   # warm page cache (no --preread_images in this recipe)
run_arm() {
  local name=$1; shift
  mkdir -p $O/$name; echo "$*" > $O/$name/arm_env.txt
  ( env "$@" EXTRA_FLAGS="--auto_iter_max 3" RELION_BIN=$B OUTDIR=$O/$name/run bash $T/gpu_lock.sh bash $T/fixtures/TRPV5-50K.sh > $O/$name/run.log 2>&1 ) &
  local pid=$!
  bash $T/tools/runmon.sh $O/$name/runmon.csv $pid $T/datasets/EMPIAR-10256/subset50k.mrcs > /dev/null 2>&1 &
  wait $pid
  echo "$name: $(grep -a WALL_SECONDS $O/$name/run.log) $(grep -a EXIT_CODE $O/$name/run.log)"
}
run_arm timers RELION_STAGE_TIMERS=1
mkdir -p $O/nsys/tmp
run_arm nsys TMPDIR=$O/nsys/tmp "RANK_WRAPPER=/opt/cuda/current/bin/nsys profile -t cuda -s none --cpuctxsw=none -o $O/nsys/prof_%q{OMPI_COMM_WORLD_RANK} -f true"
sleep 60
for q in $O/nsys/prof_*.qdstrm; do [ -e "$q" ] || continue; [ -e "${q%.qdstrm}.nsys-rep" ] && [ -s "${q%.qdstrm}.nsys-rep" ] || /opt/nvidia/nsight-systems/2025.6.3/host-linux-x64/QdstrmImporter -i $q > /dev/null 2>&1; done
mkdir -p $O/nsys/tmp2
for r in $O/nsys/prof_1.nsys-rep $O/nsys/prof_2.nsys-rep; do SQLITE_TMPDIR=$O/nsys/tmp2 /opt/cuda/current/bin/nsys export -t sqlite -o ${r%.nsys-rep}.sqlite -f true $r > /dev/null 2>&1; done
echo CAMPAIGN_DONE
