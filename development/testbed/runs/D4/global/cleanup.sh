#!/bin/bash
# Delete the per-iteration refine maps of the D4 global-only campaign runs (user cleanup rule: after a run is
# scored, remove every run_it*.mrc in its run dir).
# Scope: runs/D4/global/{bg,ha,rib}/* and runs/D4/global/trunk/{ha,rib} only.
# NEVER runs/D4/fp3/trunk/bg (or any other fp3 path) - those are checked below and excluded explicitly.
# Kept: final maps (run_class001.mrc, run_half?_class001_unfil.mrc), run/pp/ (postprocess.star + PDFs),
#       per-iteration STARs (run_it*_*.star), logs, runmon.csv, inventory.
# Run under the bench lock. Manifest: runs/D4/global/deleted_files.txt (paths relative to the testbed root).
set -eu
T=/opt/relion-opt-tools/testbed; C=$T/runs/D4/global
cd "$T"
exec 8<>/tmp/relion-opt-build-or-bench.lock; flock -x 8
{ find runs/D4/global/bg runs/D4/global/ha runs/D4/global/rib runs/D4/global/trunk/ha runs/D4/global/trunk/rib \
    -name 'run_it*.mrc' \( -type f -o -type l \) -print 2>/dev/null | sort
} > "$C/deleted_files.txt"
if grep -q '^runs/D4/fp3/' "$C/deleted_files.txt"; then echo "REFUSING: fp3 path in manifest" >&2; exit 2; fi
xargs -a "$C/deleted_files.txt" rm -f
echo "deleted $(wc -l < "$C/deleted_files.txt") files"
