#!/bin/bash
# runmon.sh OUT.csv PID [STACK...]  - sample host/GPU/cgroup state every 10 s while PID lives (for regime attribution).
# Columns: epoch, loadavg1, host cpu MHz mean, cgroup cpu usage s, throttled us, cgroup file cache GB, memory.events max,
#          GPU sm/mem clock MHz, power W, temp C, util %, clocks_event_reasons, #compute procs, stack residency GB...
OUT=$1; PID=$2; shift 2; STACKS=("$@"); H=$(dirname "$(readlink -f "$0")")
hdr="epoch,ac_online,load1,cpu_mhz,cg_usage_s,cg_throttled_us,cg_file_GB,cg_max_events,sm_mhz,mem_mhz,power_w,temp_c,util,reasons,ncompute"
for s in "${STACKS[@]}"; do hdr="$hdr,res_$(basename "$(dirname "$s")")"; done; echo "$hdr" > "$OUT"
while kill -0 "$PID" 2>/dev/null; do
  l=$(cut -d' ' -f1 /proc/loadavg)
  mhz=$(awk -F: '/cpu MHz/{s+=$2;n++} END{if(n) printf "%.0f", s/n}' /proc/cpuinfo)
  u=$(awk '/usage_usec/{printf "%.1f",$2/1e6}' /sys/fs/cgroup/cpu.stat); th=$(awk '/throttled_usec/{print $2}' /sys/fs/cgroup/cpu.stat)
  fi=$(awk '/^file /{printf "%.2f",$2/1e9}' /sys/fs/cgroup/memory.stat); mx=$(awk '/^max /{print $2}' /sys/fs/cgroup/memory.events)
  g=$(nvidia-smi --query-gpu=clocks.sm,clocks.mem,power.draw,temperature.gpu,utilization.gpu,clocks_event_reasons.active --format=csv,noheader,nounits 2>/dev/null | tr -d ' ')
  nc=$(nvidia-smi --query-compute-apps=pid --format=csv,noheader 2>/dev/null | grep -c .)
  r=""; for s in "${STACKS[@]}"; do r="$r,$(python3 "$H/mincore.py" "$s" 2>/dev/null | awk '{print $2}')"; done
  echo "$(date +%s),$(cat /sys/class/power_supply/AC/online 2>/dev/null),$l,$mhz,$u,$th,$fi,$mx,$g,$nc$r" >> "$OUT"
  sleep 10
done
