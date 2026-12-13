#!/usr/bin/env bash
# I93-V1b + P1 fix (builds/I93g @ ad90b6dc = I93f + row-packed projector-map download (RELION_I93_FAUXPACK) + P1 check
# floors + the list-publication fix for the q10 G93.2 crash). Owner session only.
#  1. U1 multi-body H93C: VOLPACK=2 + FAUXPACK=2 (bitwise) + both P1 check modes with their floors.
#  2. L3 check arm C93H: VOLPACK=2, FAUXPACK=2, D2CACT=2, WAVGACT=2 (floors), I86 checks.
#  3. L3 timer arms (MSTEP timers, "P:  TIMING_FAUX" = calcPowerSpectrum + map download): T93HX (FAUXPACK=0) and T93H,
#     twice, interleaved (same binary).
#  4. L3 timed, twice: F93 (opt/int22), H93P (lists off), H93X (FAUXPACK=0), H93 (default).
#  5. Gates vs the pinned baseline and the q10 native control.
# Pre-registered: keep V1b default-on (POL-INTEGRATION) if every check is bitwise clean, strict FSC, and the FAUX
# bucket is lower on both ranks in both timer pairs; keep P1 if its checks sit at their floors, strict FSC, no crash in
# any list-on run, and H93 - H93P is negative in both rounds.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m runs/I93/q11)
U=runs/I93/q11-u1
for d in "$D" "$U"; do [[ ! -e $d ]] || { echo "exists: $d"; exit 2; }; done
mkdir -p "$D"
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
for b in I93e I93g; do (cd builds/$b && sha256sum -c --quiet executables.sha256) || { hdr "$b executables changed"; exit 1; }; done
python3 tools/clean_runs.py --min-free-gb 60 || exit 1
wait_quiet() {
  local n=0
  while pgrep -x cc1plus > /dev/null || pgrep -x cicc > /dev/null || pgrep -x ptxas > /dev/null || pgrep -f relion_motion_refine > /dev/null; do
    (( n++ % 30 == 0 )) && echo "  waiting for foreign CPU work to finish ($(date +%T))"
    sleep 10
  done
  [[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { hdr "NOT ON AC"; exit 3; }
}
arm() {  # NAME BUILD NTHREADS [ENV=VAL ...]; start-up timed inside the lock
  local name=$1 b=$2 nt=$3; shift 3
  mkdir "$D/$name"
  wait_quiet
  flock $L bash -c 'date +%s.%N > "$0/t0"; exec env "$@"' "$D/$name" "$@" RELION_BIN=/opt/relion-opt-tools/testbed/builds/$b/bin \
    OUTDIR="$D/$name" NTHREADS=$nt ./gpu_lock.sh bash fixtures/L3.sh > "$D/$name/run.log" 2>&1
  local t1=$(date +%s.%N)
  bash tools/postproc.sh "$D/$name" >> "$D/$name/run.log" 2>&1
  python3 runs/I93/summarise.py "$D/$name" "$(cat "$D/$name/t0")" "$t1" "$b" "$*"
  grep -h "I93_VOLPACK rank\|I93_FAUXPACK rank\|_CHECK calls\|PACK_CHECK" "$D/$name/run.log" | sort | uniq -c | head -10
}
hdr "1. U1 multi-body check arm"
wait_quiet
mkdir -p $U
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $U --points U1 --arms H93C.1
grep -h "I93_VOLPACK rank\|_CHECK calls\|MISMATCH" $U/U1-H93C.1/run.log | sort | uniq -c
python3 - <<'EOF'
import re, sys, json
j = json.load(open('runs/I93/q11-u1/U1-H93C.1/exit.json'))
log = open('runs/I93/q11-u1/U1-H93C.1/run.log', errors='replace').read()
vp = re.findall(r'I93_VOLPACK rank=(\d+) mode=2 symmetrise_calls=(\d+) reconstruct_calls=(\d+) .* checks=(\d+) mismatching=(\d+)', log)
fx = re.findall(r'I93_FAUXPACK rank=(\d+) mode=2 calls=(\d+) .* checks=(\d+) mismatching=(\d+)', log)
ok = not j.get('problems') and len(vp) >= 2 and all(int(v[3]) > 0 and int(v[4]) == 0 for v in vp) and 'MISMATCH' not in log
ok = ok and len(fx) >= 2 and all(int(f[1]) > 0 and int(f[2]) > 0 and int(f[3]) == 0 for f in fx)
print('I93_V1B_U1', 'PASS' if ok else 'FAIL', vp, fx)
sys.exit(0 if ok else 1)
EOF
u1=$?
python3 tools/clean_runs.py --apply $U > /dev/null
[[ $u1 == 0 ]] || { hdr "U1 FAILED - L3 skipped"; exit 1; }
hdr "2. L3 check arm"
arm C93H I93g 8 RELION_I93_VOLPACK=2 RELION_I93_FAUXPACK=2 RELION_I93_D2CACT=2 RELION_I93_WAVGACT=2 RELION_I86_TAB=2 RELION_I86_WGRP_CHECK=1
python3 - "$D/C93H/run.log" <<'EOF'
import re, sys
log = open(sys.argv[1], errors='replace').read()
vp = re.findall(r'I93_VOLPACK rank=(\d+) mode=2 symmetrise_calls=(\d+) reconstruct_calls=(\d+) .* checks=(\d+) mismatching=(\d+)', log)
fx = re.findall(r'I93_FAUXPACK rank=(\d+) mode=2 calls=(\d+) .* checks=(\d+) mismatching=(\d+)', log)
ok = len(vp) >= 2 and all(int(v[3]) > 0 and int(v[4]) == 0 for v in vp) and 'MISMATCH' not in log and 'EXIT_CODE 0' in log
ok = ok and len(fx) >= 2 and all(int(f[1]) > 0 and int(f[2]) > 0 and int(f[3]) == 0 for f in fx)
print('I93_V1B_L3_CHECK', 'PASS' if ok else 'FAIL', vp, fx)
sys.exit(0 if ok else 1)
EOF
[[ $? == 0 ]] || { hdr "CHECK ARM FAILED"; exit 1; }
hdr "3. L3 timer arms"
for r in 1 2; do
  arm T93HX.$r I93g 8 RELION_MSTEP_TIMERS=1 RELION_I93_FAUXPACK=0
  arm T93H.$r I93g 8 RELION_MSTEP_TIMERS=1
done
for a in T93HX.1 T93H.1 T93HX.2 T93H.2; do echo "$a $(grep -h 'TIMING_FAUX\|computeFourierTransformMap' $D/$a/mstep.txt 2>/dev/null | tr '\n' ' ' | cut -c1-300)"; done
hdr "4. L3 timed"
for r in 1 2; do
  arm F93.$r I93e 8
  arm H93P.$r I93g 8 RELION_I93_D2CACT=0 RELION_I93_WAVGACT=0
  arm H93X.$r I93g 8 RELION_I93_FAUXPACK=0
  arm H93.$r I93g 8
done
hdr "5. gates"
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 $D/F93.1 $D/F93.2 $D/H93P.1 $D/H93P.2 $D/H93X.1 $D/H93X.2 $D/H93.1 $D/H93.2 $D/C93H; echo rc_gate_pinned=$?
python3 tools/fsc_metrics.py --gate runs/I93/q10/NAT.1 $D/F93.1 $D/F93.2 $D/H93P.1 $D/H93P.2 $D/H93X.1 $D/H93X.2 $D/H93.1 $D/H93.2; echo rc_gate_native=$?
python3 runs/I93/table.py "$D" --ref H93P --json "$D/table.json"
python3 runs/I93/table.py "$D" --ref H93X | tail -3
python3 - "$D" <<'EOF'
import pathlib, sys
n = b = 0
for p in pathlib.Path(sys.argv[1]).rglob('*'):
    if p.is_file() and (p.suffix == '.mrc' or (p.name.endswith('_data.star') and not p.name.startswith(('run_it002', 'run_it003')))):
        b += p.stat().st_size; n += 1; p.unlink()
print(f'removed {n} files, {b / 1e9:.2f} GB')
EOF
hdr "QUEUE_I93_Q11_DONE"
