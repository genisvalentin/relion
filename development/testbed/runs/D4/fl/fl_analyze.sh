#!/bin/bash
# Offline analysis + trace + runmon summary helper for one specimen of the D4 FL campaign.
# MUST hold /tmp/relion-opt-build-or-bench.lock and run numpy/python at nice -n 19.
# Usage: fl_analyze.sh sp N2 FL [FL-2]
set -euo pipefail
T=/opt/relion-opt-tools/testbed; D4=$T/runs/D4; O=$D4/fl; FM=$D4/fm; H=$T/src/wt/HARNESS/tests
sp=$1; shift
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock -x 8

case $sp in
  bg)  TR=$D4/pass3b/bg2/trunk; REF=$T/runs/INT3/verify-default-1/default/run
       NAT=$D4/pass3b/bg2/cnf-1,$D4/pass3b/bg2/cnf-2; FARMS=$FM/bg/F,$FM/bg/F-2; SYM=D2; DIAM=200 ;;
  ha)  TR=$D4/pass3c/ha/trunk; REF=$T/runs/EMPIAR-10097/baseline-50k-r1
       NAT=$D4/pass3c/ha/cont; FARMS=$FM/ha/F; SYM=C3; DIAM=180 ;;
  rib) TR=$D4/pass3c/rib/trunk; REF=$T/runs/EMPIAR-10028/baseline-30k-r1
       NAT=$D4/pass3c/rib/cont; FARMS=$FM/rib/F; SYM=C1; DIAM=360 ;;
esac

C=$O/$sp; mkdir -p "$O/trace"; cd "$C"

G=$(nice -n 19 python3 - "$C/N2" <<'PY'
import glob, re, sys
orders = {}
for p in glob.glob(sys.argv[1] + '/run/run_it*_sampling.star'):
    i = int(re.search(r'it(\d+)_sampling', p).group(1))
    if i >= 1:
        for l in open(p):
            if l.startswith('_rlnHealpixOrder'):
                orders[i] = int(l.split()[1]); break
print(min(i for i, o in orders.items() if o >= 4) - 1)
PY
)

touch harness_rows.md
[[ -f summary.md ]] && { cat harness_rows.md <(grep "(suffix)" summary.md || true) | awk 'NF && !s[$0]++' > h.tmp && mv h.tmp harness_rows.md; }

FL_DIRS=()
IT_ARGS=("trunk=$TR:trunk" "N2=$C/N2:it003")
ES_ALL=("N2=$C/N2")
CKPT_MAP="N2=3"
for a in "$@"; do
  if [[ $a != N2 ]]; then
    FL_DIRS+=("$C/$a")
    IT_ARGS+=("$a=$C/$a:fl")
    ES_ALL+=("$a=$C/$a")
    CKPT_MAP="$CKPT_MAP,$a=$G"
  fi
done
FA=(); for d in ${FARMS//,/ }; do FA+=("$(basename "$d")=$d"); done
NA=(); for d in ${NAT//,/ }; do NA+=("native_$(basename "$d")=$d"); done

{ echo "# $sp: D4 FL summary (builds/D4M2 50401370; N2 from trunk it003, FL from N2 it$(printf '%03d' "$G"))"; echo
  echo "Harness rows (d4p3_fork.sh, vs frozen ref; NOTE update count/schedule cover only iterations with maps) are in harness_rows.md."; echo
  nice -n 19 python3 "$O/fl_summary.py" "$sp" "$TR" "$REF" "NATIVE=$NAT" "F=$FARMS" "$C/N2" "${FL_DIRS[@]}"; } > summary.md

{ echo "# Per-iteration tables ($sp), D4 FL campaign, builds/D4M2"; echo
  echo "FSC resolution = rlnCurrentResolution of run_itNNN_half1_model.star (final row: run_model.star); order = run_itNNN_sampling.star; wall = mtime difference of consecutive half1_model.star (first own iteration from launcher start, includes restart start-up)."; echo
  nice -n 19 python3 "$O/fl_iter_table.py" --trunk "$TR" --n2 "$C/N2" --g "$G" "${IT_ARGS[@]}"; } > iteration_tables.md

{ echo "# E-step split ($sp)"; echo
  echo "## 1. From it004 (--from 4; note FL has own log only from it$((G+1)))"; echo
  nice -n 19 python3 "$D4/pass3c/estep.py" --from 4 "${ES_ALL[@]}" "${FA[@]}" "${NA[@]}"; echo
  echo "## 2. Local phase only: from it$((G+1)) (--from $((G+1)); apples-to-apples N2 local suffix vs FL)"; echo
  nice -n 19 python3 "$D4/pass3c/estep.py" --from "$((G+1))" "${ES_ALL[@]}" "${NA[@]}"; } > estep.md

nice -n 19 python3 "$O/fl_runmon.py" "$sp" "$CKPT_MAP" "$C" > runmon_summary.md

{ for a in "$@"; do
    echo "## $a (HOST_LOADAVG / WALL / EXIT)"
    grep -E "HOST_LOADAVG|WALL_SECONDS|EXIT_CODE" "$a/run.log" || true
    echo "## $a env.txt"
    cat "$a/env.txt" || true
    echo "## $a D4 lines"
    grep -E "^ ?D4M|^ ?D4P3 " "$a/run.log" || echo "(none)"
    echo
  done; } > d4_lines.txt

for a in "$@"; do
  if [[ ! -f "$O/trace/${sp}_${a}.npz" ]]; then
    echo "[$(date -u +%FT%TZ)] d4_trace $sp/$a"
    nice -n 19 python3 "$H/d4_trace.py" "$C/$a/run" "$O/trace/${sp}_${a}" --sym "$SYM" --diameter "$DIAM" > "$O/trace/${sp}_${a}.log"
  fi
done

nice -n 19 python3 "$O/fl_diag.py" "$sp" "$O/trace" "$@" > "$O/trace/${sp}_diag.md"
echo "analysed $sp (g=$G): $*"
