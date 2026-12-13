#!/bin/bash
# Usage: gpu_lock.sh <command...>  — run a command holding the shared GPU lock; refuse if another compute process uses the GPU.
LOCK=/opt/relion-opt-tools/testbed/gpu.lock
exec 9>"$LOCK"
flock 9
others=$(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader 2>/dev/null | grep -v "^$" | grep -v "nvidia-cuda-mps-server" )
if [ -n "$others" ] && [ -z "$GPU_LOCK_ALLOW_BUSY" ]; then echo "GPU busy: $others" >&2; exit 75; fi
echo "HOST_LOADAVG $(cut -d" " -f1-3 /proc/loadavg) TOP_CPU: $(ps -eo pcpu,comm --sort=-pcpu | sed -n 2,4p | tr -s " " | tr "\n" ";")" >&2
"$@"
