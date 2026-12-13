#!/bin/bash
# X10 diagnostic 3: FIX-TRPV5-50K order-3 global iterations (it6-7) GPU busy attribution on v7 head builds/BP8.
# nsys collection delayed past it1-5 (-y 375 -d 190). NOT scored timing.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/X10/trpv5g; B=$T/builds/BP8/bin
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
cd $T
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock -x 8
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/BP8 && sha256sum -c executables.sha256 > /dev/null) || exit 4
cat $T/datasets/EMPIAR-10256/subset50k.mrcs > /dev/null
N=$O/nsys3; mkdir -p $N/tmp $N/tmp2; echo "nsys -y 375 -d 190, auto_iter_max 7" > $N/arm_env.txt
( TMPDIR=$N/tmp RANK_WRAPPER="/opt/cuda/current/bin/nsys profile -t cuda -s none --cpuctxsw=none -y 375 -d 190 -o $N/prof_%q{OMPI_COMM_WORLD_RANK} -f true" \
  EXTRA_FLAGS="--auto_iter_max 7" RELION_BIN=$B OUTDIR=$N/run bash $T/gpu_lock.sh bash $T/fixtures/TRPV5-50K.sh > $N/run.log 2>&1 ) &
pid=$!; bash $T/tools/runmon.sh $N/runmon.csv $pid > /dev/null 2>&1 & wait $pid
echo "nsys3: $(grep -a WALL_SECONDS $N/run.log) $(grep -a EXIT_CODE $N/run.log)"
sleep 30
for q in $N/prof_*.qdstrm; do [ -e "$q" ] || continue; [ -s "${q%.qdstrm}.nsys-rep" ] || /opt/nvidia/nsight-systems/2025.6.3/host-linux-x64/QdstrmImporter -i $q > /dev/null 2>&1; done
for r in $N/prof_1.nsys-rep $N/prof_2.nsys-rep; do SQLITE_TMPDIR=$N/tmp2 /opt/cuda/current/bin/nsys export -t sqlite -o ${r%.nsys-rep}.sqlite -f true $r > /dev/null 2>&1; done
rm -f $N/run/run_it00[1-6]_*.mrc
echo CAMPAIGN3_DONE
