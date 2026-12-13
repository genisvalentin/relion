#!/bin/bash
# RELION_BP8_DUMP on follower ranks only (900 calls from call 100, every 5); leader plain
if [ "${OMPI_COMM_WORLD_RANK:-0}" != "0" ]; then
  export RELION_BP8_DUMP=/opt/relion-opt-tools/testbed/runs/I64/dacc-r1/U1-OCAP.1/bp8dump/r${OMPI_COMM_WORLD_RANK}.dump RELION_BP8_DUMP_AT=100 RELION_BP8_DUMP_N=900 RELION_BP8_DUMP_STEP=5
fi
exec "$@"
