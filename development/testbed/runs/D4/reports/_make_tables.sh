#!/bin/bash
# Generate per-iteration tables (md + json) for every D4 run listed in the task.
set -u
T=/opt/relion-opt-tools/testbed
R=$T/runs/D4
O=$R/reports
LOG=$O/_logs
mkdir -p "$LOG"
: > $LOG/tables.log

BG="pass3b/bg2/trunk pass3b/bg2/cnf-1 pass3b/bg2/cnf-2 fl/bg/N2 pass3b/bg2/p3g-1 pass3b/bg2/p3g-2 pass3b/bg2/p3f-1 pass3b/bg2/p3f-2 fm/bg/F fm/bg/F-2 fm/bg/M fm/bg/M-2 fm/bg/MG fm/bg/MG-2 m2/bg/M2 m2/bg/M2-2 m2/bg/MG2 m2/bg/MG2-2 fl/bg/FL fl/bg/FL-2 ladder/bg/PL-v ladder/bg/PLF-v ladder/bg/PLF-2 ladder/bg/PLF-3 ladder/bg/R5 ladder/bg/R7 fp3/bg/FP3 fp3/bg/FP3-2 fp3/trunk/bg global/bg/GO global/bg/GOF"
HA="pass3c/ha/trunk pass3c/ha/cont fl/ha/N2 pass3c/ha/p3g pass3c/ha/p3f fm/ha/F m2/ha/M2 m2/ha/MG2 fl/ha/FL ladder/ha/PL ladder/ha/PLF ladder/ha/PLF-b fp3/trunk/ha fp3/ha/FP3 global/trunk/ha global/ha/GO global/ha/GOF"
RIB="pass3c/rib/trunk pass3c/rib/cont fl/rib/N2 pass3c/rib/p3g pass3c/rib/p3f fm/rib/F m2/rib/M2 m2/rib/MG2 fl/rib/FL ladder/rib/PL ladder/rib/PLF fp3/trunk/rib fp3/rib/FP3 global/trunk/rib global/rib/GO global/rib/GOF"

for pair in bg:"$BG" ha:"$HA" rib:"$RIB"; do
  sp=${pair%%:*}; runs=${pair#*:}
  mkdir -p "$O/$sp/tables"
  for r in $runs; do
    flat=$(echo "$r" | tr '/' '_')
    md="$O/$sp/tables/$flat.md"; js="$O/$sp/tables/$flat.json"
    extra=""
    case "$r" in ladder/*|global/bg/GO|global/bg/GOF|global/ha/GO|global/ha/GOF|global/rib/GO|global/rib/GOF) extra="--log-kv D4L";; esac
    if ! python3 "$T/tools/refine_report.py" table "$R/$r" --md "$md" --json "$js" $extra \
         > "$LOG/table_${sp}_${flat}.out" 2> "$LOG/table_${sp}_${flat}.err"; then
      echo "FAIL $sp $r rc=$?" >> $LOG/tables.log
      echo "=== FAIL $sp $r" >> $LOG/tables.log
      cat "$LOG/table_${sp}_${flat}.err" >> $LOG/tables.log
    else
      echo "OK $sp $r -> $(basename "$md")" >> $LOG/tables.log
    fi
  done
done
echo "--- summary"; grep -c '^OK' $LOG/tables.log; grep '^FAIL' $LOG/tables.log || echo "no failures"
