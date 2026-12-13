#!/bin/bash
# H12 census: nsys -t cuda,nvtx on follower rank 1 of FIX-BG-L3 (builds/$B, --j ${NTHREADS:-8}) with NVTX stage
# ranges, then fair-share attribution of the GPU-busy timeline (union_share.py) for local it11-20, global it3-10
# and it2. Deletes the report and the sqlite after the analysis.
set -u
T=/opt/relion-opt-tools/testbed; O=${O:-$T/runs/H12/census}; B=${B:-H11}
export SQLITE_TMPDIR=$T/runs/tmp
mkdir -p $SQLITE_TMPDIR
O=$O B=$B bash $T/runs/H10/census.sh "$@" > $O.census.out 2>&1 || true
# census.sh cleans the run dir but keeps the report and sqlite
grep -a "census run\|export rc" $O.census.out
for w in "11 20" "3 10" "2 2"; do python3 $T/runs/H12/union_share.py $O/prof_r1.sqlite $w 32; echo; done
rm -f $O/prof_r1.nsys-rep   # H14: sqlite kept for the API census (deleted after it)
echo H12_CENSUS_DONE
