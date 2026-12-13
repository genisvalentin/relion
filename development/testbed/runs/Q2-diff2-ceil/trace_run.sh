#!/bin/bash
set -euo pipefail
export Q2_TRACE_OUTPUT=$2 LAUNCH="env LD_PRELOAD=$1"
exec bash "$3"
