#!/bin/bash
# Delete per-iteration maps of runs/D4/fl/<sp> (run_it*.mrc files/symlinks + inventory per-iteration pp maps);
# keeps stars (*.star), final maps (run_class001.mrc, run_half?_class001_unfil.mrc), run/pp/, inventory/trajectory.*,
# and runmon.csv. Run ONLY after all FL runs AND scoring/verification for <sp> have completed, under the bench lock.
set -euo pipefail
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock -x 8
cd /opt/relion-opt-tools/testbed/runs/D4/fl
for sp in "$@"; do
  find "$sp" \( -name 'run_it*.mrc' -o -path '*/inventory/*/pp/*.mrc' \) \( -type f -o -type l \) -print >> deleted_files.txt
  find "$sp" \( -name 'run_it*.mrc' -o -path '*/inventory/*/pp/*.mrc' \) \( -type f -o -type l \) -delete
done
wc -l deleted_files.txt
