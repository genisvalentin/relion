#!/usr/bin/env bash
# Score A2w L2 parity (runs/A2w/parity): on vs off (rep1), floors off r1-r2 and on r1-r2; column byte compare of
# run_it001_data.star; identity of model star and class map. Run OUTSIDE timing windows (NumPy).
# Usage: score.sh [CAMPAIGN_DIR] [REGIME...]   (default G3 L5; RG3 RE2 are blocked, see BLOCKED_RG3_RE2.txt)
set -uo pipefail
W=$(realpath "$(dirname "${BASH_SOURCE[0]}")"); C=${1:-$W}; shift || true; REGS=${*:-G3 L5}
th() { case $1 in L5|L5noise) echo L5;; G2) echo G2;; *) echo G3;; esac; }
for R in $REGS; do
  t=$(th $R)
  A2_TH_REGIME=$t python3 -B $W/a2_score.py $C off on $R | sed -n '3,$p' | grep "^| $R"
  A2_TH_REGIME=$t A2_REP_REF=1 A2_REP_CAND=2 python3 -B $W/a2_score.py $C off off $R | grep "^| $R" | sed "s/^| $R /| $R floor off r1-r2 /"
  A2_TH_REGIME=$t A2_REP_REF=1 A2_REP_CAND=2 python3 -B $W/a2_score.py $C on on $R | grep "^| $R" | sed "s/^| $R /| $R floor on r1-r2 /"
done
echo; echo "Column byte compare (run_it001_data.star)"
for R in $REGS; do
  for p in "off/rep1 on/rep1" "off/rep1 off/rep2" "on/rep1 on/rep2"; do set -- $p
    echo "$R $1 vs $2: $(python3 $W/a2_colcmp.py $C/$R/$1/run/run_it001_data.star $C/$R/$2/run/run_it001_data.star)"
    for f in run_it001_model.star run_it001_class001.mrc run_it001_half1_class001.mrc; do
      [[ -f $C/$R/$1/run/$f ]] && { cmp -s $C/$R/$1/run/$f $C/$R/$2/run/$f && echo "   $f identical" || echo "   $f differs"; }
    done
  done
done
