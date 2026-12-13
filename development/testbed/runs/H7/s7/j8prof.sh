#!/bin/bash
# H7-S7 diagnostics at the new operating point --j 8 (head builds/I59 = opt/int6 @ 342ae688), FIX-BG-L3:
#  1. nsys -t cuda on both followers: per-iteration two-follower GPU busy, kernel classes (runs/X10/local/local_kern.py)
#  2. host CPU sampling + context switches on follower rank 1 (cpuprof.sh, NVTX stages)
# Diagnostic runs; walls do not count.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/H7/s7/j8; B=${B:-I59}; J=${J:-8}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha) j=$J"
P=$O/prof; D=$O/nsys; rm -rf $P $D $O/tmp; mkdir -p $P $D $O/tmp
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env NTHREADS=$J TMPDIR=$O/tmp "RANK_WRAPPER=/opt/cuda/current/bin/nsys profile -t cuda -s none --cpuctxsw=none -o $P/prof_%q{OMPI_COMM_WORLD_RANK} -f true" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run timeout 2400 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 )
echo "1. cuda trace $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log)"
for r in 1 2; do
  /opt/cuda/current/bin/nsys export -t sqlite -o $P/prof_$r.sqlite -f true $P/prof_$r.nsys-rep > $P/export_$r.log 2>&1; echo "export r$r rc=$?"
done
rm -f $P/*.nsys-rep $P/prof_0*; rm -rf $O/tmp
python3 $T/runs/X10/local/local_kern.py 0.15 $D/run.log $P/prof_1.sqlite $P/prof_2.sqlite > $O/local_kern.out 2>&1; echo "local_kern rc=$?"
bash $T/tools/clean_run.sh $D > /dev/null
echo "2. cpu sampling rank 1"
O=$O/cpuprof bash $T/runs/H7/s7/cpuprof.sh NTHREADS=$J
python3 $T/runs/H7/s7/cpu_samples.py $O/cpuprof/prof_r1.sqlite 11 20 35 > $O/cpu_local.out 2>&1; echo "cpu_samples rc=$?"
echo J8PROF_DONE
