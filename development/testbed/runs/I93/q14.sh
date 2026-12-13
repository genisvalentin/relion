#!/usr/bin/env bash
# opt/int24 = opt/int23 + I93-S1 FFTW cleanup fix (80eba324, builds/I93i): one FIX-BG-L3 run (integration budget rule) with
# the S1 check mode (RELION_I93_INITOVL=2 = overlap + bitwise check of the initial low-pass), then the strict gates
# against the pinned baseline and the same-session native control of 2026-12-10 (q10/NAT.1).
set -uo pipefail
T=/opt/relion-opt-tools/testbed; cd "$T"
for v in ${!RELION_@}; do unset "$v"; done
D=$T/runs/I93/q14; [[ ! -e $D ]] || exit 2; mkdir -p "$D/C94"
[[ $(</sys/class/power_supply/AC/online) == 1 ]] || exit 3
(cd builds/I93i && cat source.sha && sha256sum -c --quiet executables.sha256) > "$D/build.txt" || exit 4
flock -x /tmp/relion-opt-build-or-bench.lock env RELION_I93_INITOVL=2 RELION_BIN=$T/builds/I93i/bin OUTDIR=$D/C94 NTHREADS=8 \
  ./gpu_lock.sh bash fixtures/L3.sh > "$D/C94/run.log" 2>&1
grep -h "WALL_SECONDS\|EXIT_CODE\|I93: rank 1 overlapped" "$D/C94/run.log" | cut -c1-160
bash tools/postproc.sh "$D/C94" > "$D/C94/postprocess.log" 2>&1; echo rc_pp=$?
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 "$D/C94"; echo rc_gate_pinned=$?
python3 tools/fsc_metrics.py --gate runs/I93/q10/NAT.1 "$D/C94"; echo rc_gate_native=$?
python3 tools/clean_runs.py --apply "$D" | tail -1
echo Q14_DONE
