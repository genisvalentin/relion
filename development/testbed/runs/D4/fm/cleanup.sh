#!/bin/bash
# Delete per-iteration maps of runs/D4/fm/<sp> (run_it*.mrc files/symlinks + inventory per-iteration pp maps);
# keeps final maps (run_class001, run_half?_class001_unfil) and run/pp. Run under the bench lock, after scoring.
set -eu
cd /opt/relion-opt-tools/testbed/runs/D4/fm
for sp in "$@"; do
  find $sp \( -name 'run_it*.mrc' -o -path '*/inventory/*/pp/*.mrc' \) \( -type f -o -type l \) -print >> deleted_files.txt
  find $sp \( -name 'run_it*.mrc' -o -path '*/inventory/*/pp/*.mrc' \) \( -type f -o -type l \) -delete
done
wc -l deleted_files.txt
