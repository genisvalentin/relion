#!/usr/bin/env bash
# dummy regime used to test run_regime.sh --dry-run without a GPU.
# It honours the runner contract: uses $RELION_BIN and writes to $OUTDIR.
set -uo pipefail
echo "dummy regime: RELION_BIN=${RELION_BIN:-<unset>} OUTDIR=${OUTDIR:-<unset>}"
if [[ -n "${OUTDIR:-}" ]]; then
  echo "hello from dummy regime" > "$OUTDIR/dummy.out"
fi
sleep 1
# emit a couple of fake printTimes lines so parse_timers has something to chew on
printf '%-35s: %s sec (%d microsec/operation)\n' "expectation" "1.001" 1001000
printf '%-35s: %s sec (%d microsec/operation)\n' "maximization" "0.002" 2000
echo "dummy regime done"
