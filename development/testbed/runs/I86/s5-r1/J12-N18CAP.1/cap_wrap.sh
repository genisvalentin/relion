#!/bin/bash
# RELION_BP8_DUMP on follower ranks only (500 calls from call 400, every 9); leader plain
if [ "${OMPI_COMM_WORLD_RANK:-0}" != "0" ]; then
  export RELION_BP8_DUMP=/opt/relion-opt-tools/testbed/runs/I86/s5-r1/J12-N18CAP.1/bp8dump/r${OMPI_COMM_WORLD_RANK}.dump RELION_BP8_DUMP_AT=400 RELION_BP8_DUMP_N=500 RELION_BP8_DUMP_STEP=9
fi
exec "$@"
