#!/bin/bash
# compare.md / compare.json per specimen, all runs, first = native reference, --from-iter 3.
set -u
T=/opt/relion-opt-tools/testbed; R=$T/runs/D4; O=$R/reports; LOG=$O/_logs
mkdir -p "$LOG"; : > $LOG/compare.log

BG="native-cnf1=pass3b/bg2/cnf-1 native-trunk=pass3b/bg2/trunk native-cnf2=pass3b/bg2/cnf-2 N2=fl/bg/N2 p3g=pass3b/bg2/p3g-1 p3g-2=pass3b/bg2/p3g-2 p3f=pass3b/bg2/p3f-1 p3f-2=pass3b/bg2/p3f-2 F=fm/bg/F F-2=fm/bg/F-2 M=fm/bg/M M-2=fm/bg/M-2 MG=fm/bg/MG MG-2=fm/bg/MG-2 M2=m2/bg/M2 M2-2=m2/bg/M2-2 MG2=m2/bg/MG2 MG2-2=m2/bg/MG2-2 FL=fl/bg/FL FL-2=fl/bg/FL-2 PL=ladder/bg/PL-v PLF=ladder/bg/PLF-v PLF-2=ladder/bg/PLF-2 PLF-3=ladder/bg/PLF-3 R5=ladder/bg/R5 R7=ladder/bg/R7 FP3=fp3/bg/FP3 FP3-2=fp3/bg/FP3-2 native-trunk2=fp3/trunk/bg GO=global/bg/GO GOF=global/bg/GOF"
HA="native-cont=pass3c/ha/cont native-trunk=pass3c/ha/trunk N2=fl/ha/N2 p3g=pass3c/ha/p3g p3f=pass3c/ha/p3f F=fm/ha/F M2=m2/ha/M2 MG2=m2/ha/MG2 FL=fl/ha/FL PL=ladder/ha/PL PLF=ladder/ha/PLF PLF-b=ladder/ha/PLF-b FP3=fp3/ha/FP3 native-trunk2=fp3/trunk/ha GO=global/ha/GO GOF=global/ha/GOF native-trunk3=global/trunk/ha"
RIB="native-cont=pass3c/rib/cont native-trunk=pass3c/rib/trunk N2=fl/rib/N2 p3g=pass3c/rib/p3g p3f=pass3c/rib/p3f F=fm/rib/F M2=m2/rib/M2 MG2=m2/rib/MG2 FL=fl/rib/FL PL=ladder/rib/PL PLF=ladder/rib/PLF FP3=fp3/rib/FP3 native-trunk2=fp3/trunk/rib GO=global/rib/GO GOF=global/rib/GOF native-trunk3=global/trunk/rib"

for pair in bg:"$BG" ha:"$HA" rib:"$RIB"; do
  sp=${pair%%:*}; args=""
  # strip quotes from the packed list and expand into label=RUN tokens
  for tok in ${pair#*:}; do
    lbl=${tok%%=*}; dir=${tok#*=}
    args="$args $lbl=$R/$dir"
  done
  if ! python3 "$T/tools/refine_report.py" compare $args --from-iter 3 \
       --md "$O/$sp/compare.md" --json "$O/$sp/compare.json" \
       > "$LOG/compare_$sp.out" 2> "$LOG/compare_$sp.err"; then
    echo "FAIL $sp rc=$?" >> $LOG/compare.log; cat "$LOG/compare_$sp.err" >> $LOG/compare.log
  else
    echo "OK $sp" >> $LOG/compare.log
  fi
done
cat $LOG/compare.log; echo "=== bg compare"; cat $O/bg/compare.md
