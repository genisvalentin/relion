#!/usr/bin/env bash
# Engagement gate, then (only if it passes) the timed screen pair.
set -uo pipefail
H=/opt/relion-opt-tools/testbed/src/wt/I47/tests/i47_ribosome.sh
R=/opt/relion-opt-tools/testbed/runs/I47
bash $H engage $R/engage-1 > $R/engage-1.log 2>&1; e=$?; echo $e > $R/engage-1.exit
[[ $e == 0 ]] || { echo "ENGAGE_FAIL $e"; exit $e; }
bash $H screen $R/screen-1 > $R/screen-1.log 2>&1; s=$?; echo $s > $R/screen-1.exit
echo "ENGAGE 0 SCREEN $s"; exit $s
