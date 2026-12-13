#!/usr/bin/env bash
# I95 Phase 0: FIX-RIB-CLS CPU baselines, full 25 iterations, interleaved: NAT.1 F.1 NAT.2 F.2
# (NAT = builds/NAT-master pristine upstream master; F = builds/I93i = opt/int24 on the CPU path, MSTEP timers on).
# Keeps the final iteration (it025 data/model/class maps) for the floors (class agreement, occupancy, paired maps);
# deletes every earlier iteration's maps and data STARs (optimiser STARs kept as wall receipts).
set -uo pipefail
T=/opt/relion-opt-tools/testbed; cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
D=$T/runs/I95/p0; [[ ! -e $D ]] || exit 2; mkdir -p "$D"
[[ $(</sys/class/power_supply/AC/online) == 1 ]] || exit 3
for b in NAT-master I93i; do (cd builds/$b && cat source.sha && sha256sum -c --quiet executables.sha256); done > "$D/builds.txt" || exit 4
(cd runs/I62/fixture-288-r2 && sha256sum -c --quiet inputs.sha256) || exit 5
run() { local n=$1 b=$2; shift 2
  flock -x /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$b/bin OUTDIR=$D/$n \
    bash fixtures/RIBCLS.sh > "$D/$n.log" 2>&1
  echo "P0 $n $(grep -h 'WALL_SECONDS\|EXIT_CODE' $D/$n.log | tr '\n' ' ')"
  python3 - "$D/$n" <<'PY'
import pathlib, sys, re
d = pathlib.Path(sys.argv[1])
for p in d.iterdir():
    m = re.match(r'run_it(\d+)_', p.name)
    if m and int(m.group(1)) != 25 and (p.suffix == '.mrc' or p.name.endswith('_data.star')):
        p.unlink()
PY
}
run NAT.1 NAT-master
run F.1 I93i RELION_MSTEP_TIMERS=1
run NAT.2 NAT-master
run F.2 I93i RELION_MSTEP_TIMERS=1
echo P0_DONE
