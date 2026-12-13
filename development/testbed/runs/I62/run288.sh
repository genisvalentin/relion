#!/usr/bin/env bash
set -euo pipefail
T=/opt/relion-opt-tools/testbed
cd "$T"
(cd runs/I62/pilot-288-r1; sha256sum -c inputs.sha256)
python3 -u runs/I62/prepare288.py runs/I62/fixture-288-r1
(cd runs/I62/fixture-288-r1; sha256sum -c inputs.sha256)
./gpu_lock.sh python3 -u runs/I62/baseline288.py runs/I62/fixture-288-r1 runs/I62/baseline-288-r1
python3 -u runs/I62/report_baseline.py runs/I62/baseline-288-r1
