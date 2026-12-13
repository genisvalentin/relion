#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
R=$T/runs/A1
S=$T/src/wt/A1-fp32
B=$T/builds/A1-fp32
export RELION_BIN=$B/bin
export PYTHONPATH=$R/pydeps${PYTHONPATH:+:$PYTHONPATH}
export LD_LIBRARY_PATH=/opt/cuda/current/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
ctest --test-dir "$B" --output-on-failure

# Unmodified vendored Catch2 predates dynamic SIGSTKSZ; pass the upstream
# opt-out only for this standalone regression executable, not the refine build.
python3 - "$S" "$B" "$R" <<'PY'
from pathlib import Path
import shlex
import subprocess
import sys
source, build, runs = map(Path, sys.argv[1:])
tests = build / 'tests'
target = tests / 'CMakeFiles/tests.dir'
flags = dict(line.split(' = ', 1) for line in (target / 'flags.make').read_text().splitlines() if line.startswith('CXX_'))
obj = runs / 'legacy-tests.o'
exe = runs / 'legacy-tests'
cmd = ['/usr/bin/mpicxx', '-DCATCH_CONFIG_NO_POSIX_SIGNALS']
for key in ['CXX_DEFINES', 'CXX_INCLUDES', 'CXX_FLAGS']:
    cmd += shlex.split(flags[key])
subprocess.run(cmd + ['-c', str(source / 'tests/tests.cpp'), '-o', str(obj)], check=True)
link = shlex.split((target / 'link.txt').read_text())
link[link.index('CMakeFiles/tests.dir/tests.cpp.o')] = str(obj)
link[link.index('../bin/tests')] = str(exe)
subprocess.run(link, cwd=tests, check=True)
subprocess.run([str(exe)], cwd=tests, check=True)
PY

for mode in 0 1; do
    out=$R/L5/expanded_guard/$mode
    mkdir -p "$out"
    env OUTDIR="$out" RELION_D2C_IMPL=2 RELION_A1_FP32="$mode" RELION_A1_CHECK=16 \
        SUBSET=sub200 NTHREADS=4 "$T/gpu_lock.sh" bash "$T/fixtures/regimes/L5.sh" > "$out/stdout.txt" 2> "$out/stderr.txt"
    if grep '^A1_CHECK ' "$out/stderr.txt"; then echo 'A1 should not override K1 expanded' >&2; exit 1; fi
done
python3 "$T/tools/compare_runs.py" "$R/L5/expanded_guard/0/run_it001_data.star" "$R/L5/expanded_guard/1/run_it001_data.star" \
    --mapA "$R/L5/expanded_guard/0/run_it001_class001.mrc" --mapB "$R/L5/expanded_guard/1/run_it001_class001.mrc" \
    --json "$R/L5/expanded_guard/compare.json"
