#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
b=${1:?build directory}
d=${2:?new receipt directory}
cpu=${3:-4}
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(<"/sys/devices/system/cpu/cpu${cpu}/cpufreq/energy_performance_preference") == performance ]]
exec 9<>/tmp/relion-opt-build-or-bench.lock
flock 9
mkdir "$d"
sha256sum "$b/selector" "$b/healpix_sampling.cpp" selector.cpp build-screen.py "$0" > "$d/inputs.sha256"
{ date -u; g++ -dumpfullversion; lscpu; uptime; echo "BENCH_CPU $cpu"; } > "$d/host.txt"
for order in 7 8 9; do
    for sym in C1 D2; do
        out="$d/$sym-$order.txt"
        taskset -c "$cpu" env -i PATH=/usr/bin:/bin "$b/selector" "$order" "$sym" > "$out"
        grep -qx H5_SCREEN_PASS "$out"
        printf 'H5_SCREEN_PASS %s %s\n' "$sym" "$order"
    done
done
sha256sum -c "$d/inputs.sha256"
