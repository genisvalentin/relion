#!/bin/bash
# Delete per-iteration maps of runs/D4/m2/<sp> (run_it*.mrc files/symlinks + inventory per-iteration pp maps);
# keeps stars (*.star), final maps (run_class001.mrc, run_half?_class001_unfil.mrc), run/pp/, and frozen-state
# d4m2 files (run_it*_half*_d4m2.txt). Run under the bench lock, after scoring and verification.
set -euo pipefail
cd /opt/relion-opt-tools/testbed/runs/D4/m2
for sp in "$@"; do
  find "$sp" \( -name 'run_it*.mrc' -o -path '*/inventory/*/pp/*.mrc' \) \( -type f -o -type l \) -print >> deleted_files.txt
  find "$sp" \( -name 'run_it*.mrc' -o -path '*/inventory/*/pp/*.mrc' \) \( -type f -o -type l \) -delete
done
wc -l deleted_files.txt
