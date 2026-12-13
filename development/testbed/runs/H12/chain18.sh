#!/bin/bash
# chain 18 (builds/H14c = wp/H14 @ 3b93b77b: H14b + barrier after the image-cache reservation): j8 census + API census
# (the H14b j8 census crashed: a follower sized its pool before the other follower's cache buffer existed).
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
export SQLITE_TMPDIR=$T/runs/tmp
grep -q BUILD_OK build_h14c.out || { echo "NO BUILD"; exit 1; }
NTHREADS=8 O=$T/runs/H12/census_h14j8 B=H14c bash census.sh > census_h14j8.out 2>&1
grep -a -v "^\s*$" census_h14j8.out | head -120
for w in "3 10" "11 20" "2 2"; do
  P=1; [[ $w == "3 10" || $w == "2 2" ]] && P=3
  echo "== j8 API census iters $w"; PER_PART=$P python3 api_census.py census_h14j8/prof_r1.sqlite $w 16
done
rm -f census_h14j8/prof_r1.sqlite
echo "CHAIN18_DONE $(date +%T)"
