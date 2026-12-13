#!/usr/bin/env bash
# Compile + link a probe source against builds/<B> exactly like relion_refine (refine.dir flags and link line).
# usage: link_probe.sh <source.cpp> <output binary> [build name, default I66]
set -euo pipefail
T=/opt/relion-opt-tools/testbed
src=$(readlink -f "$1"); out=$(readlink -f "$2" 2>/dev/null || echo "$2")
B=$T/builds/${3:-I66}
F=$B/src/apps/CMakeFiles/refine.dir/flags.make
obj=$out.o
eval "mpicxx $(sed -n 's/^CXX_DEFINES = //p' "$F") $(sed -n 's/^CXX_INCLUDES = //p' "$F") $(sed -n 's/^CXX_FLAGS = //p' "$F") -c '$src' -o '$obj'"
link=$(cat "$B/src/apps/CMakeFiles/refine.dir/link.txt")
link=${link/CMakeFiles\/refine.dir\/refine.cpp.o -o ..\/..\/bin\/relion_refine /$obj -o $out }
(cd "$B/src/apps" && eval "$link")
echo "linked $out"
