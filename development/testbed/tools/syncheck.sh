#!/bin/bash
# Syntax-check a set of source files of a worktree with the flags of an existing build (relion_lib target).
# Usage: syncheck.sh <worktree> <ref build> file1.cpp [file2.cpp ...]   (paths relative to src/)
set -u
T=/opt/relion-opt-tools/testbed; WT=$1; RB=$2; shift 2
f=$T/builds/$RB/src/apps/CMakeFiles/relion_lib.dir/flags.make
DEF=$(grep "^CXX_DEFINES" $f | cut -d= -f2- | sed "s#/src/wt/[A-Za-z0-9_-]*#/src/wt/$WT#g")
INC=$(grep "^CXX_INCLUDES" $f | cut -d= -f2- | sed "s#/src/wt/[A-Za-z0-9_-]*#/src/wt/$WT#g")
FL=$(grep "^CXX_FLAGS" $f | cut -d= -f2-)
rc=0
for s in "$@"; do
  nice -n 19 /usr/bin/c++ $DEF $INC $FL -fsyntax-only $T/src/wt/$WT/src/$s > /tmp/syn_$$.log 2>&1 || rc=1
  echo "$s: $(grep -c ' error' /tmp/syn_$$.log) errors"; grep -m8 "error" /tmp/syn_$$.log
done
rm -f /tmp/syn_$$.log
exit $rc
