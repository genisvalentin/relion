#!/bin/bash
# H7-S7 diagnostic: GPU context-switch trace at the --j 8 operating point (FIX-BG-L3, builds/$B).
# nsys on follower rank 1 with NVTX (iteration ranges) + system-scope GPU context switches (both followers' contexts).
# No CUDA API tracing, so the host timeline is close to an untraced run. The profiled run's wall does not count.
set -u
T=/opt/relion-opt-tools/testbed; O=${O:-$T/runs/H7/s7/ctxsw}; B=${B:-H7S7}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha)"
rm -rf $O/tmp; mkdir -p $O/tmp
cat > $O/wrap.sh <<EOF
#!/bin/bash
if [ "\${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t nvtx -s none --cpuctxsw=none --gpuctxsw=true ${NSYS_EXTRA:-} -o $O/prof_r1 -f true "\$@"
else
  exec "\$@"
fi
EOF
chmod +x $O/wrap.sh
D=$O/run; rm -rf $D; mkdir -p $D
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env RELION_NVTX_STAGES=1 "$@" TMPDIR=$O/tmp RANK_WRAPPER=$O/wrap.sh RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run timeout 2400 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 )
echo "ctxsw $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log)"
/opt/cuda/current/bin/nsys export -t sqlite -o $O/prof_r1.sqlite -f true $O/prof_r1.nsys-rep > $O/export.log 2>&1; echo "export rc=$?"
rm -rf $O/tmp
bash $T/tools/clean_run.sh $D > /dev/null
ls -la $O
echo CTXSW_DONE
