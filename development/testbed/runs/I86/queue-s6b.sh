#!/usr/bin/env bash
# I86 slice 6 in-run stage (wp/I86-bp8-col @ $1; the offline gate passed: col 0.925, colp 0.907 of tab, column check
# 0 / 589.5M mismatches, memcheck 0). Build builds/I86h; U1 check modes (column vs table bitwise, plus INT18's table and
# group checks), then off / col / colp with maps kept and compared with the off arm; J12 interleaved S6, S6COL, S6COLP,
# S6COLP, S6COL, S6. Pre-registered rule: vault Issues/I86.md (slice 6). Owner session only.
set -u
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_DISABLE_PTX_JIT CUDA_FORCE_PTX_JIT CUDA_CACHE_PATH CUDA_LAUNCH_BLOCKING
hdr() { echo "== $1 $(date +%H:%M:%S) load=$(cut -d' ' -f1-3 /proc/loadavg) free=$(df -BG --output=avail /opt | tail -1)"; }
sha=${1:?pinned sha of wp/I86-bp8-col}
L=/tmp/relion-opt-build-or-bench.lock
D=runs/I86/s6-r2
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
hdr "I86h build"
bash runs/I86/build_s6.sh "$sha" I86h > runs/I86/build_s6.out 2>&1; echo rc_build=$?
tail -3 runs/I86/build_s6.out
grep -q "I86H_BUILD_PASS" runs/I86/build_s6.out || { hdr "BUILD FAILED"; exit 1; }
mkdir -p $D
hdr "U1: check modes, then off / col / colp (maps kept)"
KEEP_OUTPUTS=1 flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points U1 --arms S6COLC.1,S6COLPC.1,S6.1,S6COL.1,S6COLP.1
python3 - <<'EOF'
import json, glob, sys
fs = {f.split('/')[-2]: json.load(open(f)) for f in glob.glob('runs/I86/s6-r2/U1-*/exit.json')}
for k, j in sorted(fs.items()):
    print(k, round(j.get('wall_s', 0), 1), j.get('problems'), j.get('i86_tab'), j.get('i86_tab_check'), j.get('i86_wgrp_check'))
ok = set(fs) == {'U1-S6COLC.1', 'U1-S6COLPC.1', 'U1-S6.1', 'U1-S6COL.1', 'U1-S6COLP.1'} and not any(j.get('problems') for j in fs.values())
ok = ok and all(c[2] == 0 for a in ('U1-S6COLC.1', 'U1-S6COLPC.1') for c in fs[a].get('i86_tab_check') or [[0, 0, 1]])
print('I86_S6_U1', 'PASS' if ok else 'FAIL')
sys.exit(0 if ok else 1)
EOF
u1=$?
for X in S6COL.1 S6COLP.1; do
  python3 runs/I64/mapcmp.py $D/U1-S6.1 $D/U1-$X --json $D/mapcmp_U1_$X.json > $D/mapcmp_U1_$X.txt; echo rc_m_$X=$?
  python3 runs/I64/posecmp.py $D/U1-S6.1 $D/U1-$X > $D/posecmp_U1_$X.txt 2>&1; echo rc_p_$X=$?
  echo "#### U1 S6.1 vs $X"; grep -v it000 $D/mapcmp_U1_$X.txt | head -8; head -4 $D/posecmp_U1_$X.txt
done
python3 tools/clean_runs.py --apply $D
[[ $u1 == 0 ]] || { hdr "U1 FAILED - J12 skipped"; exit 1; }
hdr "J12 interleaved: S6, S6COL, S6COLP, S6COLP, S6COL, S6"
flock $L ./gpu_lock.sh python3 -u runs/I63/census.py $D --points J12 --arms S6.1,S6COL.1,S6COLP.1,S6COLP.2,S6COL.2,S6.2
python3 - <<'EOF'
import json, glob
for f in sorted(glob.glob('runs/I86/s6-r2/J12-S6*/exit.json')):
    j = json.load(open(f)); print(f.split('/')[-2], round(j.get('wall_s', 0), 1), j.get('problems'))
EOF
python3 tools/clean_runs.py --apply $D
du -sh $D
hdr "I86_S6_INRUN_DONE"
