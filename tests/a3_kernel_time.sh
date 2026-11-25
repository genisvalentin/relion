#!/usr/bin/env bash
# A3 diagnostic (not timing evidence for a claim): coarse-kernel GPU time in one L2 regime under nsys CUDA trace,
# for a given RELION_D2C_IMPL. Usage: a3_kernel_time.sh OUTDIR REGIME IMPL [BUILD=builds/DEF1]
set -euo pipefail
T=/opt/relion-opt-tools/testbed; C=$1; R=$2; I=$3; B=${4:-builds/DEF1}
if [[ ${5:-} != --locked ]]; then unset GPU_LOCK_ALLOW_BUSY; exec flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" bash "$0" "$C" "$R" "$I" "$B" --locked; fi
[[ -e $C ]] && { echo exists; exit 2; }
mkdir -p "$C/tmp"
for v in ${!RELION_@}; do unset "$v"; done
export RELION_BIN=$T/$B/bin OUTDIR=$C/run TMPDIR=$C/tmp OPENBLAS_NUM_THREADS=1 RELION_D2C_IMPL=$I
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export LAUNCH="/opt/cuda/current/bin/nsys profile -t cuda --sample=none --cpuctxsw=none -f true -o $C/prof"
bash $T/fixtures/regimes/$R.sh > "$C/regime.log" 2>&1
grep -q "EXIT_CODE 0" "$C/regime.log"
/opt/cuda/current/bin/nsys stats -q --report cuda_gpu_kern_sum --format csv "$C/prof.nsys-rep" > "$C/kern.csv"
find "$C/run" -name '*.mrc' -delete
python3 - "$C/kern.csv" <<'E'
import csv, sys
rows = [r for r in csv.DictReader(l for l in open(sys.argv[1]) if l.strip() and not l.startswith('Processing'))]
for r in rows:
    if 'diff2_coarse' in r['Name'] or 'prep' in r['Name']:
        print(f"{r['Name'][:60]:60s} n={r['Instances']:>6s} total={float(r['Total Time (ns)'])/1e6:9.2f} ms avg={float(r['Avg (ns)'])/1e3:8.1f} us")
E
grep WALL "$C/regime.log"
