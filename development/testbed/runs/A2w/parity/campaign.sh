#!/usr/bin/env bash
# A2w campaign (runs/A2w). Same binary builds/A2w @ 18f23ed4 (wp/A2-weights).
#   off = RELION_A2_PRIOR_CACHE=0 (previous path), on = RELION_A2_PRIOR_CACHE_STATS=1 (cache on, per-worker counters).
# Phases:
#   parity : L2 G3 RG3 L5 RE2, 2 reps per arm interleaved, order reversed in rep 2
#   timers : one extra rep each of G3 and RG3, on and off, with RELION_STAGE_TIMERS=1
set -euo pipefail
T=/opt/relion-opt-tools/testbed; W=$(realpath "$(dirname "${BASH_SOURCE[0]}")"); O=$T/runs/A2w/parity
RUN=$W/a2_runs.sh
for ph in "$@"; do case $ph in
parity)
  bash $RUN $O "G3 RG3 L5 RE2" 2 \
    off@builds/A2w:RELION_A2_PRIOR_CACHE=0 on@builds/A2w:RELION_A2_PRIOR_CACHE_STATS=1 ;;
timers)
  bash $RUN $O/timers "G3 RG3" 1 \
    off@builds/A2w:RELION_A2_PRIOR_CACHE=0,RELION_STAGE_TIMERS=1 on@builds/A2w:RELION_A2_PRIOR_CACHE_STATS=1,RELION_STAGE_TIMERS=1 ;;
*) echo "unknown phase $ph" >&2; exit 2 ;;
esac; done
