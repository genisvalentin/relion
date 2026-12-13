#!/usr/bin/env bash
# Recheck H15 under the historical rank-1 trace; no timings are scored.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=$(realpath -m "${1:?fresh campaign directory required}")
B=H7FineDefault
built=bca0d4902e7a69d68285e1650ff2ddab2f587e12
head=3b5f1654c19226f79a765a97ff484d834c02de19
repo=$T/src/relion
probe=$T/runs/BacklogReview-20261206/probe-event-teardown.sh
[[ ! -e $D && $(< "$T/builds/$B/source.sha") == "$built" ]]
[[ $(git -C "$repo" rev-parse 'relion-opt-v10^{}') == "$head" ]]
[[ $(git -C "$repo" rev-parse "$built^{tree}") == "$(git -C "$repo" rev-parse "$head^{tree}")" ]]
[[ -x /opt/cuda/current/bin/nsys && -r $probe && $(< /sys/class/power_supply/AC/online) == 1 ]]
mkdir -p "$D"
{
  printf 'tag_sha=%s\nbuild_sha=%s\n' "$head" "$built"
  /opt/cuda/current/bin/nsys --version
  nvidia-smi --query-gpu=driver_version,name --format=csv,noheader
  sha256sum "$probe" "$T/fixtures/L3.sh" "$0"
  (cd "$T/builds/$B" && sha256sum -c executables.sha256)
} > "$D/build.txt"
# The legacy probe normally shortens the workload; a blank argument prevents that.
# It normally sets MEMPROBE=1; override it to match the failed run, not the clean followups.
unset CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for arm in trace-a plain trace-b; do
  mode=cuda,nvtx
  [[ $arm != plain ]] || mode=none
  rc=0
  TRACE_MODE="$mode" PROBE_EXTRA_FLAGS=' ' timeout 270 bash "$probe" "$D/$arm" "$B" RELION_H8_MEMPROBE=0 > "$D/$arm.out" 2>&1 || rc=$?
  printf '%s\t%s\t%s\n' "$arm" "$mode" "$rc" | tee -a "$D/probe-exits.tsv"
done
python3 - "$D" <<'PY' | tee "$D/result.txt"
import re
import sys
from pathlib import Path
p = Path(sys.argv[1])
rows = [line.split('\t') for line in (p/'probe-exits.tsv').read_text().splitlines()]
assert [name for name, _, _ in rows] == ['trace-a', 'plain', 'trace-b']
for arm, mode, status in rows:
    d = p/arm
    log = (d/'run.log').read_text(errors='replace')
    child = re.findall(r'^EXIT_CODE (\d+)\s*$', log, re.M)
    its = sorted(int(f.name.split('_')[1][2:]) for f in (d/'run').glob('run_it[0-9][0-9][0-9]_half1_model.star'))
    joined = (d/'run'/'run_model.star').is_file()
    report = d/'trace.nsys-rep'
    trace = report.stat().st_size if report.is_file() else 0
    signals = sorted(set(re.findall(r'Caught signal (\d+)', log)))
    matched = 'cudaEventRecord_ptsz' in log and 'signal 11' in log and not joined
    print(f'{arm} mode={mode} probe_exit={status} mpi_exit={child} model_iterations={its} '
          f'joined={int(joined)} report_bytes={trace} signals={signals} historical_signature={int(matched)}')
    if status == '0':
        assert child == ['0'] and joined and its[-1] == 20, (arm, child, joined, its)
    else:
        assert child == [status] or status == '124', (arm, status, child)
    if mode != 'none' and status == '0':
        assert trace > 0, (arm, 'success without a trace report')
print('H15_V10_SCREEN_COMPLETE')
PY
