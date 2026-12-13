#!/bin/bash
export RELION_BP8_DUMP=/opt/relion-opt-tools/testbed/runs/H12/it2dump/dumps/bp_r${OMPI_COMM_WORLD_RANK}.dump RELION_BP8_DUMP_AT=2400 RELION_BP8_DUMP_N=8 RELION_BP8_DUMP_STEP=97
exec "$@"
