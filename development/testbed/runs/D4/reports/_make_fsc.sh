#!/bin/bash
# FSC overlays: strategies, native floor, and per-iteration evolution for native-cont/F/PL.
set -u
T=/opt/relion-opt-tools/testbed; R=$T/runs/D4; O=$R/reports; LOG=$O/_logs
mkdir -p "$LOG"; : > $LOG/fsc.log

run() { # label outfile  args...
  local lbl=$1 out=$2; shift 2
  if ! python3 "$T/tools/refine_report.py" fsc "$@" --svg "$out" --md "${out%.svg}.md" \
       > "$LOG/fsc_${lbl}.out" 2> "$LOG/fsc_${lbl}.err"; then
    echo "FAIL $lbl rc=$?" >> $LOG/fsc.log; cat "$LOG/fsc_${lbl}.err" >> $LOG/fsc.log
  else echo "OK $lbl" >> $LOG/fsc.log; fi
}

# ---------------- BG ----------------
BG=$R/pass3b/bg2
run bg_strategies $O/bg/fsc_strategies.svg --diff \
  --title "D4 BG: refinement strategies (corrected FSC, final)" \
  "native=$BG/cnf-1" "p3g=$BG/p3g-1" "p3f=$BG/p3f-1" "F=$R/fm/bg/F" "M2=$R/m2/bg/M2" \
  "MG2=$R/m2/bg/MG2" "FL=$R/fl/bg/FL" "PL=$R/ladder/bg/PL-v" "PLF=$R/ladder/bg/PLF-v" "FP3=$R/fp3/bg/FP3" \
  "native-trunk2=$R/fp3/trunk/bg" "GO=$R/global/bg/GO" "GOF=$R/global/bg/GOF"

run bg_native $O/bg/fsc_native_floor.svg --diff \
  --title "D4 BG: native floor (trunk, cnf-1, cnf-2, N2)" \
  "native-trunk=$BG/trunk" "native-cnf1=$BG/cnf-1" "native-cnf2=$BG/cnf-2" "N2=$R/fl/bg/N2" \
  "native-trunk2=$R/fp3/trunk/bg"

run bg_evo_native $O/bg/fsc_evo_native-cont.svg \
  --title "D4 BG native-cnf1: gold-standard FSC per iteration" "$BG/cnf-1@all"
run bg_evo_F $O/bg/fsc_evo_F.svg \
  --title "D4 BG F: gold-standard FSC per iteration" "$R/fm/bg/F@all"
run bg_evo_PL $O/bg/fsc_evo_PL.svg \
  --title "D4 BG PL: gold-standard FSC per iteration" "$R/ladder/bg/PL-v@all"

# ---------------- HA ----------------
HA=$R/pass3c/ha
run ha_strategies $O/ha/fsc_strategies.svg --diff \
  --title "D4 HA: refinement strategies (corrected FSC, final)" \
  "native=$HA/cont" "p3g=$HA/p3g" "p3f=$HA/p3f" "F=$R/fm/ha/F" "M2=$R/m2/ha/M2" \
  "MG2=$R/m2/ha/MG2" "FL=$R/fl/ha/FL" "PL=$R/ladder/ha/PL" "PLF=$R/ladder/ha/PLF-b" \
  "FP3=$R/fp3/ha/FP3" "native-trunk2=$R/fp3/trunk/ha" "GO=$R/global/ha/GO" "GOF=$R/global/ha/GOF"

run ha_native $O/ha/fsc_native_floor.svg --diff \
  --title "D4 HA: native floor (trunk, cont, N2)" \
  "native-trunk=$HA/trunk" "native-cont=$HA/cont" "N2=$R/fl/ha/N2" "native-trunk2=$R/fp3/trunk/ha" "native-trunk3=$R/global/trunk/ha"

run ha_evo_native $O/ha/fsc_evo_native-cont.svg \
  --title "D4 HA native-cont: gold-standard FSC per iteration" "$HA/cont@all"
run ha_evo_F $O/ha/fsc_evo_F.svg \
  --title "D4 HA F: gold-standard FSC per iteration" "$R/fm/ha/F@all"
run ha_evo_PL $O/ha/fsc_evo_PL.svg \
  --title "D4 HA PL: gold-standard FSC per iteration" "$R/ladder/ha/PL@all"

# ---------------- RIB ----------------
RIB=$R/pass3c/rib
run rib_strategies $O/rib/fsc_strategies.svg --diff \
  --title "D4 RIB: refinement strategies (corrected FSC, final)" \
  "native=$RIB/cont" "p3g=$RIB/p3g" "p3f=$RIB/p3f" "F=$R/fm/rib/F" "M2=$R/m2/rib/M2" \
  "MG2=$R/m2/rib/MG2" "FL=$R/fl/rib/FL" "PL=$R/ladder/rib/PL" "PLF=$R/ladder/rib/PLF" \
  "FP3=$R/fp3/rib/FP3" "native-trunk2=$R/fp3/trunk/rib" "GO=$R/global/rib/GO" "GOF=$R/global/rib/GOF"

run rib_native $O/rib/fsc_native_floor.svg --diff \
  --title "D4 RIB: native floor (trunk, cont, N2)" \
  "native-trunk=$RIB/trunk" "native-cont=$RIB/cont" "N2=$R/fl/rib/N2" "native-trunk2=$R/fp3/trunk/rib" "native-trunk3=$R/global/trunk/rib"

run rib_evo_native $O/rib/fsc_evo_native-cont.svg \
  --title "D4 RIB native-cont: gold-standard FSC per iteration" "$RIB/cont@all"
run rib_evo_F $O/rib/fsc_evo_F.svg \
  --title "D4 RIB F: gold-standard FSC per iteration" "$R/fm/rib/F@all"
run rib_evo_PL $O/rib/fsc_evo_PL.svg \
  --title "D4 RIB PL: gold-standard FSC per iteration" "$R/ladder/rib/PL@all"

echo "=== log"; grep -c '^OK' $LOG/fsc.log; grep -A15 '^FAIL' $LOG/fsc.log || echo "no failures"
