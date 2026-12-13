#!/bin/bash
# Analysis for one specimen of the D4 F/M/MG campaign (read-only on run dirs; light Python).
# Usage: fm_analyze.sh sp ARM...   (ARM = F, M, MG, F-2 ...; dirs runs/D4/fm/<sp>/<ARM>)
set -u
T=/opt/relion-opt-tools/testbed; D4=$T/runs/D4; O=$D4/fm; S=$T/src/wt/D4M/tests; sp=$1; shift
case $sp in
  bg)  TR=$D4/pass3b/bg2/trunk; REF=$T/runs/INT3/verify-default-1/default/run; NAT=$D4/pass3b/bg2/cnf-1,$D4/pass3b/bg2/cnf-2 ;;
  ha)  TR=$D4/pass3c/ha/trunk; REF=$T/runs/EMPIAR-10097/baseline-50k-r1; NAT=$D4/pass3c/ha/cont ;;
  rib) TR=$D4/pass3c/rib/trunk; REF=$T/runs/EMPIAR-10028/baseline-30k-r1; NAT=$D4/pass3c/rib/cont ;;
esac
C=$O/$sp; cd $C
A=(); for a in "$@"; do [[ -f $a/run/run_model.star ]] && A+=("$a=$C/$a"); done
# harness rows (contain "(suffix)") are appended to summary.md by d4p3_fork.sh; keep them in harness_rows.md
touch harness_rows.md; [[ -f summary.md ]] && cat harness_rows.md <(grep "(suffix)" summary.md) | awk '!s[$0]++' > h.tmp && mv h.tmp harness_rows.md
{ echo "# $sp: D4 F/M/MG summary (builds/D4M 9acefb04; forks from trunk it003)"; echo
  echo "Harness rows (d4p3_fork.sh, vs frozen ref; NOTE its update count/schedule cover only iterations with maps, i.e. from it003) are in harness_rows.md."; echo
  python3 $O/fm_summary.py $sp $TR $REF NATIVE=$NAT "${A[@]}"; } > summary.md
{ echo "# Per-iteration tables ($sp), D4 F/M/MG, builds/D4M"; echo
  echo "Method as runs/D4/pass3c/iter_table.py: FSC resolution = rlnCurrentResolution of run_itNNN_half1_model.star (final row: run_model.star); order = run_itNNN_sampling.star; wall = mtime difference of consecutive half1_model.star (first own iteration from launcher start, includes restart start-up); rows 0-3 = trunk."; echo
  python3 $D4/pass3c/iter_table.py --trunk $TR trunk=$TR "${A[@]}"; } > iteration_tables.md
{ echo "# E-step split ($sp), runs/D4/pass3c/estep.py --from 4 (global = order<4, local = order>=4)"; echo
  python3 $D4/pass3c/estep.py --from 4 "${A[@]}" $(for d in ${NAT//,/ }; do echo "native_$(basename $d)=$d"; done); } > estep.md
{ for a in "$@"; do echo "## $a"; grep -E "^ ?D4M |^ ?D4P3 " $a/run.log || echo "(none)"; echo; done; } > d4_lines.txt
{ for a in "$@"; do [[ $a == F* ]] && continue; echo "## $a d4m_traj_check"; python3 $S/d4m_traj_check.py $a/run $a/run.log 2>&1 | tail -25
    if [[ $a == MG* ]]; then echo "## $a d4m_gate_check"; python3 $S/d4m_gate_check.py $a/run.log $a/run $TR/run 2>&1 | tail -30; fi; echo; done; } > d4_checks.md
echo "analysed $sp: ${A[*]}"
