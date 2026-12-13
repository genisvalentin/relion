#!/bin/bash
# chain 16 (builds/H14b = wp/H14 @ 442e4d98, H14a + initialise scopes): serial-phase census (RELION_MSTEP_TIMERS=1)
# and the nsys GPU-union census of rank 1 (turns in every iteration), both at --j 8, untimed.
set -u
T=/opt/relion-opt-tools/testbed
cd $T/runs/H12
grep -q BUILD_OK build_h14b.out || { echo "NO BUILD"; exit 1; }
echo "== phases $(date +%T)"
B=H14b O=$T/runs/H12/h14ph ARMS="ph8:NTHREADS=8,RELION_MSTEP_TIMERS=1" bash $T/runs/H10/ab.sh > h14ph.out 2>&1
grep -a "WALL_SECONDS" h14ph.out
python3 - h14ph/ph8/run.log > h14ph/mstep_summary.txt <<'EOF'
import re, sys, collections
rows = collections.defaultdict(dict)
for l in open(sys.argv[1], errors='replace'):
    m = re.match(r'MSTEP rank=(\d+)\s+(.*?)\s+wall_s\s+([\d.]+)\s+calls\s+(\d+)', l.strip())
    if m: rows[m.group(2)][int(m.group(1))] = (float(m.group(3)), int(m.group(4)))
for k, v in sorted(rows.items(), key=lambda kv: -max(x[0] for x in kv[1].values())):
    print(f"{k:55s} " + " ".join(f"r{r}={v[r][0]:7.3f}/{v[r][1]}" for r in sorted(v)))
EOF
head -70 h14ph/mstep_summary.txt
echo "== census $(date +%T)"
O=$T/runs/H12/census_h14 B=H14b bash census.sh > census_h14.out 2>&1
grep -a -v "^\s*$" census_h14.out | head -150
echo "CHAIN16_DONE $(date +%T)"
