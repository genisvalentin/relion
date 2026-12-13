#!/bin/bash
# H7-S6 diagnostic: host CPU sampling (nsys process-tree sampling, DWARF backtraces) on follower rank 1 of FIX-BG-L3.
# usage: cpuprof.sh NAME ENV...   e.g. cpuprof.sh base RELION_H7_FIBERS=0
set -u
T=/opt/relion-opt-tools/testbed; NAME=$1; shift; O=$T/runs/H7/s6/cpuprof/$NAME; B=${B:-H7F}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
rm -rf $O; mkdir -p $O/tmp
cat > $O/wrap.sh <<EOF
#!/bin/bash
if [ "\${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda -s process-tree --cpuctxsw=process-tree --backtrace=dwarf --sampling-frequency=2000 -o $O/prof_r1 -f true "\$@"
else
  exec "\$@"
fi
EOF
chmod +x $O/wrap.sh
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env "$@" TMPDIR=$O/tmp RANK_WRAPPER=$O/wrap.sh RELION_BIN=$T/builds/$B/bin OUTDIR=$O/run timeout 2400 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $O/run.log 2>&1 )
echo "cpuprof $NAME $(grep -a WALL_SECONDS $O/run.log) $(grep -a EXIT_CODE $O/run.log)"
/opt/cuda/current/bin/nsys export -t sqlite -o $O/prof_r1.sqlite -f true $O/prof_r1.nsys-rep > $O/export.log 2>&1; echo "export rc=$?"
rm -rf $O/tmp
bash $T/tools/clean_run.sh $O/run > /dev/null
python3 -c "
import pathlib
for f in pathlib.Path('$O/run').rglob('*.mrc'): f.unlink()
"
echo CPUPROF_DONE
