#!/bin/bash
# Delete per-iteration maps of pass3c (run_it*.mrc + inventory per-iteration pp maps); keep trunk it003 checkpoint maps,
# final maps (run_class001, run_half?_class001_unfil) and run/pp. Run under the bench lock.
set -eu
cd /opt/relion-opt-tools/testbed/runs/D4/pass3c
find ha rib \( -name 'run_it*.mrc' -o -path '*/inventory/*/pp/*.mrc' \) \( -type f -o -type l \) \
  ! -path '*/trunk/run/run_it003_*' -print > deleted_files.txt
xargs -a deleted_files.txt rm -f
wc -l deleted_files.txt
