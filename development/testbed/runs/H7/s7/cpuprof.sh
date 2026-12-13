#!/bin/bash
# H7-S7 step 1 (diagnostic): host CPU sampling profile of follower rank 1 on FIX-BG-L3, head build builds/I59
# (= opt/int6 @ 342ae688). nsys: NVTX stage ranges (RELION_NVTX_STAGES=1: acc stage scopes on worker threads,
# `iter NNN` on the follower main thread) + process-tree CPU IP/backtrace sampling (DWARF unwinding, the build has no
# frame pointers) + context switches. No CUDA tracing, so CUPTI callbacks do not inflate the host profile.
# The profiled run's wall does not count. usage: cpuprof.sh [ENV=VAL ...]   (extra env for the run)
set -u
T=/opt/relion-opt-tools/testbed; O=${O:-$T/runs/H7/s7/cpuprof}; B=${B:-I59}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha)"
rm -rf $O/tmp; mkdir -p $O/tmp
cat > $O/wrap.sh <<EOF
#!/bin/bash
if [ "\${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t nvtx -s process-tree -b dwarf --cpuctxsw=process-tree ${NSYS_EXTRA:-} -o $O/prof_r1 -f true "\$@"
else
  exec "\$@"
fi
EOF
chmod +x $O/wrap.sh
D=$O/run; rm -rf $D; mkdir -p $D
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env RELION_NVTX_STAGES=1 "$@" TMPDIR=$O/tmp RANK_WRAPPER=$O/wrap.sh RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run timeout 2400 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 )
echo "cpuprof $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log)"
/opt/cuda/current/bin/nsys export -t sqlite -o $O/prof_r1.sqlite -f true $O/prof_r1.nsys-rep > $O/export.log 2>&1; echo "export rc=$?"
rm -rf $O/tmp
bash $T/tools/clean_run.sh $D > /dev/null
ls -la $O
echo CPUPROF_DONE
