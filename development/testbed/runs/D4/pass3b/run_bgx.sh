#!/bin/bash
# New native trunk with builds/D4P3d (writes rlnSamplingPerturbInstanceExact), then --continue forks from its it003.
# Usage: run_bg2.sh [trunk] arm[=ENV,ENV] ...
set -e
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4P3/tests; C=${CAMPAIGN:-$T/runs/D4/pass3b/bg2}; B=${BUILD:-builds/D4P3d}
REF=$T/runs/INT3/verify-default-1/default/run
mkdir -p $C
for arm in "$@"; do
  if [[ $arm == trunk ]]; then
    bash $T/src/wt/HARNESS/tests/d0_fork.sh $B $REF $C "trunk:${TRUNK_ENV:-}" > $C/trunk.out 2>&1 || echo "TRUNK FAILED"
    continue
  fi
  name=${arm%%=*}; envs=""; [[ $arm == *=* ]] && envs=${arm#*=}
  bash $S/d4p3_fork.sh $B $C/trunk 3 $C/$name $REF "$envs" > $C/$name.out 2>&1 || echo "ARM $name FAILED"
done
echo CHAIN_DONE
