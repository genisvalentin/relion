#!/usr/bin/env bash
# Use either src/wt/INT2 (expect RED) or src/wt/I17-image-ref (expect GREEN).
set -euo pipefail
T=/opt/relion-opt-tools/testbed
R=$T/runs/I17-image-ref
S=$1
out=$2
c++ -std=c++17 -O2 -fno-builtin-memcpy -I"$S" "$R/image_copy_test.cpp" \
    "$T/builds/INT2-bench/lib/librelion_lib.a" -lfftw3 -Wl,--wrap=memcpy -o "$out"
rc=0; "$out" || rc=$?
printf 'TEST_EXIT=%s\n' "$rc"
exit "$rc"
