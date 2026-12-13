#!/bin/bash
# H7-S8 diagnostic: CUDA trace (nsys -t cuda) of follower rank 1 at j8, FIX-BG-L3, builds/$B with extra env ($@),
# then the per-particle GPU work census of the local iterations (work_items.py). The traced run's wall does not count.
set -u
T=/opt/relion-opt-tools/testbed; O=${O:-$T/runs/H7/s8/trace}; B=${B:-H7S8}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha) env: $*"
rm -rf $O/tmp; mkdir -p $O/tmp
cat > $O/wrap.sh <<EOF
#!/bin/bash
if [ "\${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda -s none --cpuctxsw=none -o $O/prof_r1 -f true "\$@"
else
  exec "\$@"
fi
EOF
chmod +x $O/wrap.sh
D=$O/run; rm -rf $D; mkdir -p $D
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env NTHREADS=8 "$@" TMPDIR=$O/tmp RANK_WRAPPER=$O/wrap.sh RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run timeout 2400 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 )
echo "trace $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log)"
/opt/cuda/current/bin/nsys export -t sqlite -o $O/prof_r1.sqlite -f true $O/prof_r1.nsys-rep > $O/export.log 2>&1; echo "export rc=$?"
rm -f $O/prof_r1.nsys-rep; rm -rf $O/tmp
python3 $T/runs/H7/s7/work_items.py $O/prof_r1.sqlite 12 21 0.15 > $O/work_items.out 2>&1; echo "work_items rc=$?"
bash $T/tools/clean_run.sh $D > /dev/null
echo TRACE_DONE
