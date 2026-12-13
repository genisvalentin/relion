#!/usr/bin/env bash
# I92 step 3 + I93 phase 0/1 on FIX-BG-L3 (n3/j8). Owner session only.
#  1. U1 multi-body smoke of opt/int21 (= opt/int20 + v13): N21C (I86 table/group + I72 device-tail checks), N21G
#     (I72 GPU-sum check), N21 (default). Every check > 0 comparisons, within bound, no problems.
#  2. BG check arm C93 (builds/I93a, untimed): I93 S1/S2 check modes, I86 table/group checks, I82 fine-job check,
#     MSTEP timers.
#  3. BG timer arms T93X (I93 S1/S2 off) and T93 (default), RELION_MSTEP_TIMERS=1: the S0 start-up split (Phase 0 M1).
#  4. BG timed, interleaved twice: V13 (release v13), N21 (opt/int21), B93X (I93a with S1/S2 off), B93 (I93a default).
#     Waits for foreign compiler/polishing processes before each timed arm (laptop: one CPU pool).
#  5. Gates: every arm vs the pinned baseline (runs/L3/baseline_pad1) and vs same-session V13.1.
#  6. Phase 0 M2: nsys census of follower rank 1 on I93a (runs/H12/census.sh), union shares per iteration window.
# Each arm records: wall, launch -> it000 (start-up), per-iteration times, final -> exit (teardown), I93/I86/I82 lines.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
L=/tmp/relion-opt-build-or-bench.lock
D=$(realpath -m runs/I93/q1)
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
for d in runs/INT21/smoke-r1 runs/I93/census-r1; do [[ ! -e $d ]] || { echo "exists: $d"; exit 2; }; done
mkdir -p "$D"
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
for b in V13-Ada INT21 I93a; do (cd builds/$b && sha256sum -c --quiet executables.sha256) || { hdr "$b executables changed"; exit 1; }; done
python3 tools/clean_runs.py --min-free-gb 60 || exit 1
wait_quiet() {
  local n=0
  while pgrep -x cc1plus > /dev/null || pgrep -x cicc > /dev/null || pgrep -x ptxas > /dev/null || pgrep -f relion_motion_refine > /dev/null; do
    (( n++ % 30 == 0 )) && echo "  waiting for foreign CPU work to finish ($(date +%T))"
    sleep 10
  done
  [[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { hdr "NOT ON AC"; exit 3; }
}
arm() {  # NAME BUILD [ENV=VAL ...]
  local name=$1 b=$2; shift 2
  mkdir "$D/$name"
  wait_quiet
  local t0=$(date +%s.%N)
  flock $L env "$@" RELION_BIN=/opt/relion-opt-tools/testbed/builds/$b/bin OUTDIR="$D/$name" NTHREADS=8 \
    ./gpu_lock.sh bash fixtures/L3.sh > "$D/$name/run.log" 2>&1
  local t1=$(date +%s.%N)
  bash tools/postproc.sh "$D/$name" >> "$D/$name/run.log" 2>&1
  python3 runs/I93/summarise.py "$D/$name" "$t0" "$t1" "$b" "$*"
}
hdr "1. U1 smoke opt/int21"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py runs/INT21/smoke-r1 --points U1 --arms N21C.1,N21G.1,N21.1
python3 - <<'EOF'
import json, glob, sys
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/INT21/smoke-r1/*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab_check'), j.get('i86_wgrp_check'),
          j.get('i72_gpu_sums'), j.get('i72_dev_tails'), j.get('i72_dev_check', [])[-1:], j.get('i72_gpu_check', [])[-1:])
ok = set(fs) == {'U1-N21C.1', 'U1-N21G.1', 'U1-N21.1'} and not any(j.get('problems') for j in fs.values())
c = fs.get('U1-N21C.1', {})
ok = ok and bool(c.get('i86_tab_check')) and all(x[0] == 'ok' and x[1] > 0 and x[2] == 0 for x in c['i86_tab_check'])
ok = ok and bool(c.get('i86_wgrp_check')) and all(x[0] == 'ok' and x[2] > 0 and x[3] == 0 for x in c['i86_wgrp_check'])
ok = ok and bool(c.get('i72_dev_check')) and all(float(x[1]) < 1e-9 for x in c['i72_dev_check'])
g = fs.get('U1-N21G.1', {})
ok = ok and bool(g.get('i72_gpu_check')) and all(float(x[1]) < 1e-6 and int(x[3]) == 0 for x in g['i72_gpu_check'])
print('INT21_SMOKE', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
smoke=$?
python3 tools/clean_runs.py --apply runs/INT21/smoke-r1 > /dev/null
[[ $smoke == 0 ]] || { hdr "U1 SMOKE FAILED"; exit 1; }
hdr "2. BG check arm"
arm C93 I93a RELION_I93_PREREAD=2 RELION_I93_INITOVL=2 RELION_I86_TAB=2 RELION_I86_WGRP_CHECK=1 RELION_I82_FINE_JOBS=2 RELION_MSTEP_TIMERS=1
grep -q '"exit": "0"' "$D/C93/summary.json" || { hdr "CHECK ARM FAILED"; exit 1; }
hdr "3. BG timer arms (S0 split)"
arm T93X I93a RELION_I93_PREREAD=0 RELION_I93_INITOVL=0 RELION_MSTEP_TIMERS=1
arm T93 I93a RELION_MSTEP_TIMERS=1
hdr "4. BG timed, interleaved"
for r in 1 2; do
  arm V13.$r V13-Ada
  arm N21.$r INT21
  arm B93X.$r I93a RELION_I93_PREREAD=0 RELION_I93_INITOVL=0
  arm B93.$r I93a
done
hdr "5. gates"
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 $D/V13.1 $D/V13.2 $D/N21.1 $D/N21.2 $D/B93X.1 $D/B93X.2 $D/B93.1 $D/B93.2 $D/C93; echo rc_gate_pinned=$?
python3 tools/fsc_metrics.py --gate $D/V13.1 $D/V13.2 $D/N21.1 $D/N21.2 $D/B93X.1 $D/B93X.2 $D/B93.1 $D/B93.2; echo rc_gate_v13=$?
python3 runs/I93/table.py "$D"
# disk rule: maps go once scored; postprocess STAR, it002/it003 data STARs, optimiser STARs (wall receipts), logs stay
python3 - "$D" <<'EOF'
import pathlib, sys
n = b = 0
for p in pathlib.Path(sys.argv[1]).rglob('*'):
    if p.is_file() and (p.suffix == '.mrc' or (p.name.endswith('_data.star') and not p.name.startswith(('run_it002', 'run_it003')))):
        b += p.stat().st_size; n += 1; p.unlink()
print(f'removed {n} files, {b / 1e9:.2f} GB')
EOF
hdr "6. nsys census I93a (rank 1)"
wait_quiet
O=$(realpath -m runs/I93/census-r1) B=I93a bash runs/H12/census.sh > runs/I93/census-r1.out 2>&1
for w in "1 1" "21 21"; do python3 runs/H12/union_share.py runs/I93/census-r1/prof_r1.sqlite $w 25 >> runs/I93/census-r1.out 2>&1; echo >> runs/I93/census-r1.out; done
rm -f runs/I93/census-r1/prof_r1.sqlite
hdr "QUEUE_I93_Q1_DONE"
