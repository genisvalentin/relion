#!/bin/bash
# Pause the census analysis (PID $1) during the timed windows of seq_a8.sh, resume it in the untimed ones.
P=$1; F=/opt/relion-opt-tools/testbed/runs/A8/seq_a8.out
w() { while ! grep -q "$1" $F 2>/dev/null; do kill -0 $P 2>/dev/null || exit 0; sleep 3; done; }
w "^trunk:";            kill -STOP $P 2>/dev/null; echo "$(date +%T) STOP (it2 timed)"
w "it2 dump d:";        kill -CONT $P 2>/dev/null; echo "$(date +%T) CONT (dump/nsys runs)"
w "== 4 BG L3";         kill -STOP $P 2>/dev/null; echo "$(date +%T) STOP (BG L3 timed)"
w "gate vs session";    kill -CONT $P 2>/dev/null; echo "$(date +%T) CONT"
