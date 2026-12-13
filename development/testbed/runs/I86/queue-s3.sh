#!/usr/bin/env bash
# I86 slice 3 (wp/I86-bp8-runs @ 3ff72844: BP8 takes each orientation's pair range from the compaction) vs opt/int17.
#  1. Offline: fresh U1 capture (census OCAP); runs/I64/bp8_dacc.cu built against 77d41fe2 (INT17) and 3ff72844, same
#     flags; BB7/scalar/BP8 vs the exact (double) accumulation per body; compute-sanitizer memcheck of the new BP8.
#  2. Build builds/I86d. U1: table check mode (S3C), then S3 vs N17 with maps kept (maps, shells, poses), swept.
#  3. J14 interleaved: S3, N17, S3, N17.
# Launch from the testbed root (owner session only, see OWNER.md).
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) ac=$(cat /sys/class/power_supply/AC/online) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
L=/tmp/relion-opt-build-or-bench.lock
NV=/opt/cuda/current/bin/nvcc
D=runs/I86/s3-r1
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
mkdir -p $D/src-old $D/src-new
git -C src/wt/I86d archive 77d41fe270cd0e7761b714ce0d171718714b2174 src | tar -x -C $D/src-old
git -C src/wt/I86d archive 3ff72844 src | tar -x -C $D/src-new
hdr "harness builds"
for X in old new; do
  flock $L $NV -O3 -lineinfo --default-stream per-thread -arch=sm_89 -D_CUDA_ENABLED -Xcompiler=-fopenmp -I $D/src-$X \
    runs/I64/bp8_dacc.cu -o $D/dacc_$X > $D/build_$X.log 2>&1; echo rc_harness_$X=$?
done
[[ -x $D/dacc_old && -x $D/dacc_new ]] || { hdr "HARNESS BUILD FAILED"; exit 1; }
hdr "capture at U1"
CAP_AT=100 CAP_N=900 CAP_STEP=5 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms OCAP.1
echo rc_cap=$?
hdr "replay: INT17 BP8 (old) and slice-3 BP8 (new) vs exact"
for X in old new; do
  echo "#### $X"
  LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh python3 -u runs/I64/daccreplay.py $D/U1-OCAP.1/bp8dump $D/dacc_$X $D/replay_$X \
    | grep -E "^==|^real|^ratio|^weight|shell 1/8|shell 8/8"
done
hdr "memcheck: slice-3 BP8 on five head calls, NY=1 and 7"
H=$(awk -F'\t' 'NR>1 && $3>=200 {print $1}' $D/replay_new/calls.tsv | head -5 | sed "s#^#$D/U1-OCAP.1/bp8dump/#" | tr '\n' ' ')
for ny in 1 7; do
  LD_LIBRARY_PATH=/opt/cuda/current/lib64 flock $L ./gpu_lock.sh /opt/cuda/current/bin/compute-sanitizer --tool memcheck --print-limit 4 \
    $D/dacc_new $ny $H 2>&1 | grep -E "ERROR SUMMARY|Invalid|^calls|sync:" | head -8
done
rm -rf $D/U1-OCAP.1/bp8dump $D/src-old $D/src-new $D/dacc_old $D/dacc_new
python3 tools/clean_runs.py --apply $D
hdr "I86d build"
bash runs/I86/build_s3.sh 3ff7284495070ee922536559bfd7212e47e26d0a I86d > runs/I86/build_s3.out 2>&1; echo rc_build=$?
tail -3 runs/I86/build_s3.out
grep -q "I86D_BUILD_PASS" runs/I86/build_s3.out || { hdr "BUILD FAILED"; exit 1; }
hdr "U1: check mode, then S3 vs N17 (maps kept)"
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms S3C.1,S3.1,N17.1
python3 - <<'EOF'
import json, glob, sys
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/I86/s3-r1/U1-S3*/exit.json') + glob.glob('runs/I86/s3-r1/U1-N17*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab'), j.get('i86_tab_check'))
ok = set(fs) == {'U1-S3C.1', 'U1-S3.1', 'U1-N17.1'} and not any(j.get('problems') for j in fs.values())
ok = ok and bool(fs['U1-S3C.1'].get('i86_tab_check')) and all(c[2] == 0 for c in fs['U1-S3C.1']['i86_tab_check'])
print('I86_S3_U1', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
u1=$?
python3 runs/I64/mapcmp.py $D/U1-N17.1 $D/U1-S3.1 --json $D/mapcmp_U1.json > $D/mapcmp_U1.txt; echo rc_m=$?
python3 runs/I64/shellcmp.py $D/U1-N17.1 $D/U1-S3.1 --json $D/shellcmp_U1.json > $D/shellcmp_U1.txt; echo rc_s=$?
python3 runs/I64/posecmp.py $D/U1-N17.1 $D/U1-S3.1 > $D/posecmp_U1.txt 2>&1; echo rc_p=$?
grep -v it000 $D/mapcmp_U1.txt | head -12; head -8 $D/posecmp_U1.txt
python3 tools/clean_runs.py --apply $D
[[ $u1 == 0 ]] || { hdr "U1 FAILED - J14 skipped"; exit 1; }
hdr "J14 interleaved: S3, N17, S3, N17"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J14 --arms S3.1,N17.1,S3.2,N17.2
python3 - <<'EOF'
import json, glob
for f in sorted(glob.glob('runs/I86/s3-r1/J14-*/exit.json')):
    j = json.load(open(f)); print(f.split('/')[-2], round(j.get('wall_s', 0), 1), j.get('problems'))
EOF
python3 tools/clean_runs.py --apply $D
hdr "I86_S3_DONE"
