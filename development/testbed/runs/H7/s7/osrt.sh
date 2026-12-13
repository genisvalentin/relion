#!/bin/bash
# H7-S7 diagnostic at --j 8: OS-runtime + CUDA API + NVTX trace of follower rank 1 (head builds/I59), FIX-BG-L3.
# Lock/futex waits attributed to the enclosing CUDA runtime call (nsys_host_contention.py), windowed to local it11-20.
set -u
T=/opt/relion-opt-tools/testbed; O=${O:-$T/runs/H7/s7/osrt}; B=${B:-I59}; J=${J:-8}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
echo "build $B $(cat $T/builds/$B/source.sha) j=$J"
rm -rf $O/tmp; mkdir -p $O/tmp
cat > $O/wrap.sh <<EOF
#!/bin/bash
if [ "\${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda,nvtx,osrt -s none --cpuctxsw=none -o $O/prof_r1 -f true "\$@"
else
  exec "\$@"
fi
EOF
chmod +x $O/wrap.sh
D=$O/run; rm -rf $D; mkdir -p $D
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env RELION_NVTX_STAGES=1 NTHREADS=$J "$@" TMPDIR=$O/tmp RANK_WRAPPER=$O/wrap.sh RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run timeout 2400 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 )
echo "osrt $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log)"
/opt/cuda/current/bin/nsys export -t sqlite -o $O/prof_r1.sqlite -f true $O/prof_r1.nsys-rep > $O/export.log 2>&1; echo "export rc=$?"
rm -rf $O/tmp $O/prof_r1.nsys-rep
bash $T/tools/clean_run.sh $D > /dev/null
W=$(python3 - $O/prof_r1.sqlite <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
cols = [r[1] for r in c.execute('pragma table_info(NVTX_EVENTS)')]
txt = 'coalesce(text, (select value from StringIds where id = textId))' if 'textId' in cols else 'text'
w = [(s, e) for s, e, t in c.execute(f'select start, end, {txt} from NVTX_EVENTS where eventType = 59 and end is not null') if t and t.startswith('iter ') and 11 <= int(t.split()[1]) <= 20]
print(min(x[0] for x in w), max(x[1] for x in w))
PY
)
echo "local window $W"
python3 $T/runs/H7/s7/nsys_host_contention.py $O/prof_r1.sqlite $W > $O/contention_local.out 2>&1; echo "contention rc=$?"
cat $O/contention_local.out
echo OSRT_DONE
