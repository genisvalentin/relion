#!/bin/bash
# H7-S3 census: nsys (cuda + nvtx) on follower rank 1 only of FIX-BG-L3 with NVTX stage ranges (builds/I49c).
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/H7/s3/census; B=${B:-I49c}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
cat > $O/wrap.sh <<EOF
#!/bin/bash
if [ "\${OMPI_COMM_WORLD_RANK:-}" == "1" ]; then
  exec /opt/cuda/current/bin/nsys profile -t cuda,nvtx -s none --cpuctxsw=none -o $O/prof_r1 -f true "\$@"
else
  exec "\$@"
fi
EOF
chmod +x $O/wrap.sh
D=$O/run; rm -rf $D; mkdir -p $D
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env RELION_NVTX_STAGES=1 TMPDIR=$O RANK_WRAPPER=$O/wrap.sh RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 )
echo "census run $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log)"
/opt/cuda/current/bin/nsys export -t sqlite -o $O/prof_r1.sqlite -f true $O/prof_r1.nsys-rep > $O/export.log 2>&1; echo "export rc=$?"
for w in "3 10" "11 20" "2 2"; do python3 $T/runs/H7/s3/nsys_stage_census.py $O/prof_r1.sqlite $w; echo; done
bash $T/tools/clean_run.sh $D > /dev/null
echo CENSUS_DONE
