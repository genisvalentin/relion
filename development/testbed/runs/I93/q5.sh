#!/usr/bin/env bash
# I93 Phase 0 M3 / I92 step 3 input: capture BP8 calls of FIX-BG-L3 iteration 2 on both followers (builds/I93c, same
# BP8 path as opt/int21), then bp8_cover.py: distinct translations per call and the top-40 pair coverage (P2 gate:
# >= 70%). The dumps are deleted unless the gate passes (then a KEEP file marks them for the offline replay).
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m runs/I93/q5)
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p $D/cap $D/bp8dump
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
python3 tools/clean_runs.py --min-free-gb 60 || exit 1
cat > $D/wrap.sh <<EOF
#!/bin/bash
if [ "\${OMPI_COMM_WORLD_RANK:-0}" != "0" ]; then
  export RELION_BP8_DUMP=$D/bp8dump/r\${OMPI_COMM_WORLD_RANK}.dump RELION_BP8_DUMP_AT=${CAP_AT:-2500} RELION_BP8_DUMP_N=${CAP_N:-120} RELION_BP8_DUMP_STEP=${CAP_STEP:-11}
fi
exec "\$@"
EOF
chmod +x $D/wrap.sh
hdr "capture run"
flock $L env RANK_WRAPPER=$D/wrap.sh RELION_BIN=/opt/relion-opt-tools/testbed/builds/I93c/bin OUTDIR=$D/cap NTHREADS=8 \
  ./gpu_lock.sh bash fixtures/L3.sh > $D/cap/run.log 2>&1
grep -a "WALL_SECONDS\|EXIT_CODE" $D/cap/run.log | tail -2
ls $D/bp8dump | wc -l; du -sh $D/bp8dump
python3 - "$D" <<'EOF'
import sys, glob, struct, collections
c = collections.Counter()
for f in glob.glob(sys.argv[1] + '/bp8dump/*.dump*'):
    c[struct.unpack('12q', open(f, 'rb').read(96))[2]] += 1
print('dumps by T:', dict(c))
EOF
F=$(python3 - "$D" <<'EOF'
import sys, glob, struct
print(' '.join(f for f in sorted(glob.glob(sys.argv[1] + '/bp8dump/*.dump*')) if struct.unpack('12q', open(f, 'rb').read(96))[2] == 84))
EOF
)
python3 runs/I93/bp8_cover.py $F --k 40 | tee $D/cover40.txt
python3 runs/I93/bp8_cover.py $F --k 32 | tail -1
python3 runs/I93/bp8_cover.py $F --k 64 | tail -1
cov=$(grep -o "pair-weighted top-40 coverage: [0-9.]*" $D/cover40.txt | awk '{print $NF}')
if python3 -c "import sys; sys.exit(0 if float('${cov:-0}') >= 0.70 else 1)"; then
  echo "P2 gate PASS (coverage $cov): dumps kept"; echo "I93 P2 offline replay input (T=84 it2 calls); delete after the replay" > $D/bp8dump/KEEP
else
  echo "P2 gate FAIL (coverage $cov): dumps deleted"; rm -rf $D/bp8dump
fi
bash tools/clean_run.sh $D/cap > /dev/null 2>&1 || python3 tools/clean_runs.py --apply $D > /dev/null
du -sh $D
hdr "QUEUE_I93_Q5_DONE"
