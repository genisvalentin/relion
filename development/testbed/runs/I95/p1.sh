#!/usr/bin/env bash
# I95 p1: full FIX-RIB-CLS (25 iterations) on the GPU with the I95 fixes (builds/I95h = wp/I95 @ $1):
#  G.1 default turns + MSTEP timers, G.2 default turns, T0.1 RELION_H10_TURNS=0 (followers share the GPU concurrently).
# Scored against the Phase 0 CPU floors (runs/I95/p0, EXP-I95-BASE). Keeps it025 outputs only.
set -uo pipefail
T=/opt/relion-opt-tools/testbed; cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
SHA=$1; B=I95h; D=$T/runs/I95/p1; [[ ! -e $D ]] || exit 2; mkdir -p "$D"
[[ $(</sys/class/power_supply/AC/online) == 1 ]] || exit 3
if [[ ! -x builds/$B/bin/relion_refine_mpi ]]; then
  WT=I95 bash runs/INT21/build.sh "$SHA" "$B" > "$D/build.out" 2>&1 || { grep -a "error" "$D/build.out" | head; exit 4; }
fi
(cd builds/$B && cat source.sha && sha256sum -c --quiet executables.sha256) > "$D/build.txt" || exit 5
run() { local n=$1; shift
  flock -x /tmp/relion-opt-build-or-bench.lock env "$@" RELION_I95_SKIPALIGN_GPU=1 GPU_FLAGS="--gpu 0" \
    RELION_BIN=$T/builds/$B/bin OUTDIR=$D/$n ./gpu_lock.sh bash fixtures/RIBCLS.sh > "$D/$n.log" 2>&1
  echo "P1 $n $(grep -ah 'WALL_SECONDS\|EXIT_CODE' $D/$n.log | tr '\n' ' ')"
  python3 - "$D/$n" <<'PY'
import pathlib, sys, re
d = pathlib.Path(sys.argv[1])
t = sorted((int(p.name[6:9]), p.stat().st_mtime) for p in d.glob('run_it*_optimiser.star'))
w = [round(t[i][1] - t[i-1][1], 1) for i in range(1, len(t))]
print('   per-iteration', w[:3], '...', w[-3:], 'mean', round(sum(w) / max(len(w), 1), 2))
for p in d.iterdir():
    m = re.match(r'run_it(\d+)_', p.name)
    if m and int(m.group(1)) != 25 and (p.suffix == '.mrc' or p.name.endswith('_data.star')):
        p.unlink()
PY
}
run G.1 RELION_MSTEP_TIMERS=1
run G.2
run T0.1 RELION_H10_TURNS=0
for n in G.1 G.2 T0.1; do
  python3 runs/I95/cls_floor.py runs/I95/p0/NAT.1 "$D/$n"
done
python3 runs/I95/cls_floor.py "$D/G.1" "$D/G.2"
grep -ah "MSTEP rank=[012] " "$D/G.1.log" | grep -E " it: | E: | M: " | sort -t: -k2 | cut -c1-110
echo P1_DONE
