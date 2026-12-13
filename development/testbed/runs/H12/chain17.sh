#!/bin/bash
# chain 17: API census at --j 8 (from chain 16's kept sqlite) and a second traced run at --j 16 (builds/H14b), to see
# why global iterations slow down with more threads (driver/API time per call vs thread count).
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
export SQLITE_TMPDIR=$T/runs/tmp
for w in "3 10" "11 20"; do
  P=1; [[ $w == "3 10" ]] && P=3
  echo "== j8 API census iters $w"; PER_PART=$P python3 api_census.py census_h14/prof_r1.sqlite $w 28
done
rm -f census_h14/prof_r1.sqlite
echo "== j16 census $(date +%T)"
NTHREADS=16 O=$T/runs/H12/census_h14j16 B=H14b bash census.sh > census_h14j16.out 2>&1
grep -a -v "^\s*$" census_h14j16.out | head -60
for w in "3 10" "11 20"; do
  P=1; [[ $w == "3 10" ]] && P=3
  echo "== j16 API census iters $w"; PER_PART=$P python3 api_census.py census_h14j16/prof_r1.sqlite $w 28
done
rm -f census_h14j16/prof_r1.sqlite
echo "CHAIN17_DONE $(date +%T)"
