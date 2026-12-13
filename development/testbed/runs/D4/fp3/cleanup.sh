#!/bin/bash
# Delete the per-iteration refine maps of the rebuilt HA/RIB trunks and their FP3 forks (user cleanup rule:
# after a specimen's FP3 is scored, remove every run_it*.mrc in the new trunk and FP3 run dirs).
# Kept: final maps (run_class001.mrc, run_half?_class001_unfil.mrc), run/pp/ (postprocess.star + PDFs),
#       per-iteration STARs (run_it*_*.star), logs, runmon.csv, inventory.
# Run under the bench lock. Manifest: runs/D4/fp3/deleted_files.txt (paths relative to the testbed root).
set -eu
T=/opt/relion-opt-tools/testbed; C=$T/runs/D4/fp3
cd "$T"
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock -x 8
find runs/D4/fp3/trunk/ha runs/D4/fp3/trunk/rib runs/D4/fp3/ha/FP3 runs/D4/fp3/rib/FP3 \
  -name 'run_it*.mrc' \( -type f -o -type l \) -print | sort > "$C/deleted_files.txt"
xargs -a "$C/deleted_files.txt" rm -f
echo "deleted $(wc -l < "$C/deleted_files.txt") files"
