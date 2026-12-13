#!/bin/bash
if [ "${OMPI_COMM_WORLD_RANK:-0}" != "0" ]; then
  export RELION_BP8_DUMP=/opt/relion-opt-tools/testbed/runs/I93/q5/bp8dump/r${OMPI_COMM_WORLD_RANK}.dump RELION_BP8_DUMP_AT=2500 RELION_BP8_DUMP_N=120 RELION_BP8_DUMP_STEP=11
fi
exec "$@"
