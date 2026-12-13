#!/bin/bash
set -e
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/D4P3/tests
TR=$T/runs/D4/pass3/bg/trunk; REF=$T/runs/INT3/verify-default-1/default/run
for arm in "$@"; do
  name=${arm%%=*}; envs=${arm#*=}; [[ $arm == *=* ]] || envs=""
  bash $S/d4p3_fork.sh builds/D4P3b $TR 3 $T/runs/D4/pass3b/bg/$name $REF "$envs" > $T/runs/D4/pass3b/bg/$name.out 2>&1 || echo "ARM $name FAILED"
done
echo CHAIN_DONE
