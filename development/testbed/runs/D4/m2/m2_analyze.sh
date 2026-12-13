#!/bin/bash
# Offline analysis + trace + cleanup helper for one specimen of the D4 M2/MG2 campaign.
# Always run with nice -n 19 under /tmp/relion-opt-build-or-bench.lock so it never overlaps timed runs.
# Usage: m2_analyze.sh sp ARM...   (ARM = M2, MG2, M2-2, MG2-2)
set -euo pipefail
T=/opt/relion-opt-tools/testbed; D4=$T/runs/D4; O=$D4/m2; FM=$D4/fm; S=$T/src/wt/D4M2/tests; H=$T/src/wt/HARNESS/tests
sp=$1; shift
case $sp in
  bg)  TR=$D4/pass3b/bg2/trunk; REF=$T/runs/INT3/verify-default-1/default/run
       NAT=$D4/pass3b/bg2/cnf-1,$D4/pass3b/bg2/cnf-2; FARMS=$FM/bg/F,$FM/bg/F-2; SYM=D2; DIAM=200 ;;
  ha)  TR=$D4/pass3c/ha/trunk; REF=$T/runs/EMPIAR-10097/baseline-50k-r1
       NAT=$D4/pass3c/ha/cont; FARMS=$FM/ha/F; SYM=C3; DIAM=180 ;;
  rib) TR=$D4/pass3c/rib/trunk; REF=$T/runs/EMPIAR-10028/baseline-30k-r1
       NAT=$D4/pass3c/rib/cont; FARMS=$FM/rib/F; SYM=C1; DIAM=360 ;;
esac
C=$O/$sp; mkdir -p "$O/trace"; cd "$C"
A=(); for a in "$@"; do [[ -f $a/run/run_model.star ]] && A+=("$a=$C/$a"); done
FA=(); for d in ${FARMS//,/ }; do FA+=("$(basename "$d")=$d"); done
NA=(); for d in ${NAT//,/ }; do NA+=("native_$(basename "$d")=$d"); done

touch harness_rows.md
[[ -f summary.md ]] && { cat harness_rows.md <(grep "(suffix)" summary.md || true) | awk 'NF && !s[$0]++' > h.tmp && mv h.tmp harness_rows.md; }

{ echo "# $sp: D4 M2/MG2 summary (builds/D4M2 50401370; forks from trunk it003)"; echo
  echo "Harness rows (d4p3_fork.sh, vs frozen ref; NOTE its update count/schedule cover only iterations with maps, i.e. from it003) are in harness_rows.md."; echo
  nice -n 19 python3 "$O/m2_summary.py" "$sp" "$TR" "$REF" "NATIVE=$NAT" "F=$FARMS" "${A[@]}"; } > summary.md

{ echo "# Per-iteration tables ($sp), D4 M2/MG2, builds/D4M2"; echo
  echo "Method as runs/D4/pass3c/iter_table.py: FSC resolution = rlnCurrentResolution of run_itNNN_half1_model.star (final row: run_model.star); order = run_itNNN_sampling.star; wall = mtime difference of consecutive half1_model.star (first own iteration from launcher start, includes restart start-up); rows 0-3 = trunk."; echo
  nice -n 19 python3 "$O/m2_iter_table.py" --trunk "$TR" "trunk=$TR" "${FA[@]}" "${A[@]}"; } > iteration_tables.md

{ echo "# E-step split ($sp), runs/D4/pass3c/estep.py --from 4 (global = order<4, local = order>=4)"; echo
  nice -n 19 python3 "$D4/pass3c/estep.py" --from 4 "${A[@]}" "${FA[@]}" "${NA[@]}"; } > estep.md

{ for a in "$@"; do
    echo "## $a (HOST_LOADAVG / GPU)"
    grep -E "HOST_LOADAVG|TOP_CPU|GPU_CLOCK|WALL_SECONDS|EXIT_CODE" "$a/run.log" || true
    echo "## $a D4M2 / D4P3 lines"
    grep -E "^ ?D4M2|^ ?D4P3 " "$a/run.log" || echo "(none)"
    echo
  done; } > d4_lines.txt

{ for a in "$@"; do
    echo "## $a d4m2_check"
    nice -n 19 python3 "$S/d4m2_check.py" "$a/run" "$a/run.log" 2>&1
    if [[ $a == MG2* ]]; then
      opt_last=$(ls "$a"/run/run_it*_optimiser.star | sort | tail -1)
      echo "## $a d4m2_gate_check"
      nice -n 19 python3 "$S/d4m2_gate_check.py" "$a/run.log" "$opt_last" 2>&1
      echo "## $a d4m_gate_check"
      nice -n 19 python3 "$S/d4m_gate_check.py" "$a/run.log" "$a/run" "$TR/run" 2>&1 || true
    fi
    echo
  done; } > d4_checks.md

for a in "$@"; do
  if [[ ! -f "$O/trace/${sp}_${a}.npz" ]]; then
    echo "[$(date -u +%FT%TZ)] d4_trace $sp/$a"
    nice -n 19 python3 "$H/d4_trace.py" "$C/$a/run" "$O/trace/${sp}_${a}" --sym "$SYM" --diameter "$DIAM" > "$O/trace/${sp}_${a}.log"
  fi
done
nice -n 19 python3 "$O/m2_diag.py" "$sp" "$@" > "$O/trace/${sp}_diag.md"
cat "$O/trace/${sp}_diag.md"
echo "analysed $sp: ${A[*]}"
