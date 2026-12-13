#!/usr/bin/env bash
# Restore the testbed toolchain in a freshly created sandbox container (packages outside /opt do not persist).
# Idempotent. Also installs NumPy (testbed tools/compare_runs.py, relopt). Pins the versions recorded in 05-Test-Environment: OpenMPI 5.0.7 (Debian), CMake 3.26 (<3.27, RELION requirement).
set -euo pipefail
need=0
command -v mpirun >/dev/null || need=1
ldconfig -p | grep -q libmpi.so.40 || need=1
if [[ $need == 1 ]]; then
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq openmpi-bin=5.0.7-1 libopenmpi-dev=5.0.7-1 >/dev/null
fi
if ! cmake --version 2>/dev/null | grep -q "version 3.26"; then
  pip install -q "cmake>=3.26,<3.27"
  hash -r
fi
python3 -c "import numpy" 2>/dev/null || pip install -q --root-user-action=ignore numpy
mpirun --version | head -1
cmake --version | head -1
ldd /opt/relion-opt-tools/testbed/builds/I52/bin/relion_refine_mpi | grep -q "not found" && { echo "unresolved libraries remain"; exit 1; }
echo BOOTSTRAP_OK
