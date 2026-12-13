#!/bin/bash
# H12 it2 shape probe (diagnostic, untimed): FIX-BG-L3 on builds/H7S10 stopped after iteration 2 (--auto_iter_max 2),
# with RELION_BP8_DUMP capturing 8 back-projection calls per follower inside iteration 2 (calls 2400 + 97 k).
# The dumps hold the dense (orientation x translation) fine weights, i.e. the fine-pass candidates and significance,
# which is all that is needed to size BP8 work and the fine diff2 job structure for the broad-posterior iteration.
set -u
T=/opt/relion-opt-tools/testbed; B=${B:-H7S10}; O=${O:-$T/runs/H12/it2dump}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
rm -rf $O; mkdir -p $O/dumps
cat > $O/wrap.sh <<EOF
#!/bin/bash
export RELION_BP8_DUMP=$O/dumps/bp_r\${OMPI_COMM_WORLD_RANK}.dump RELION_BP8_DUMP_AT=2400 RELION_BP8_DUMP_N=8 RELION_BP8_DUMP_STEP=97
exec "\$@"
EOF
chmod +x $O/wrap.sh
( for v in ${!RELION_@}; do unset "$v"; done
  flock /tmp/relion-opt-build-or-bench.lock env NTHREADS=8 RELION_BIN=$T/builds/$B/bin OUTDIR=$O/run RANK_WRAPPER="$O/wrap.sh" \
    EXTRA_FLAGS="--auto_iter_max 2" timeout 900 bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $O/run.log 2>&1 )
echo "it2dump $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $O/run.log | tr '\n' ' ') build $B $(cat $T/builds/$B/source.sha)"
ls $O/dumps | head -20
bash $T/tools/clean_run.sh $O > /dev/null
echo IT2DUMP_DONE
