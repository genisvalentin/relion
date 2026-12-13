#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
d=${1:?fresh receipt directory}
candidate=${2:-host-candidate}
[[ $(</sys/class/power_supply/AC/online) == 1 ]]
[[ $(</sys/devices/system/cpu/cpu4/cpufreq/energy_performance_preference) == performance ]]
mkdir "$d"
exec 9<>/tmp/relion-opt-build-or-bench.lock
flock 9
sha256sum host-stock/selector "$candidate/selector" selector.cpp build-screen.py > "$d/inputs.sha256"
for order in 7 8 9; do
    for sym in C1 D2; do
        pre="$d/$sym-$order"
        taskset -c 4 env -i PATH=/usr/bin:/bin RELION_BB1_CHECK=1 "./$candidate/selector" "$order" "$sym" > "$pre-check.txt" 2>&1
        grep -qx H5_REAL_SELECTOR_PASS "$pre-check.txt"
        if [[ $order == 7 ]]; then
            ! grep -q H5_TREE_CHECK "$pre-check.txt"
        else
            grep -q "H5_TREE_CHECK coarse_order=$order" "$pre-check.txt"
        fi
        for block in 1 2 3; do
            arms=(stock off on)
            if [[ $block == 2 ]]; then arms=(off on stock); fi
            if [[ $block == 3 ]]; then arms=(on stock off); fi
            for arm in "${arms[@]}"; do
                tool=$candidate; switch=1
                if [[ $arm == stock ]]; then tool=host-stock; fi
                if [[ $arm == off ]]; then switch=0; fi
                taskset -c 4 env -i PATH=/usr/bin:/bin RELION_H5_TREE="$switch" "./$tool/selector" "$order" "$sym" > "$pre-$block-$arm.txt"
                grep -qx H5_REAL_SELECTOR_PASS "$pre-$block-$arm.txt"
                cmp <(grep '^REAL_CALLS ' "$pre-check.txt") <(grep '^REAL_CALLS ' "$pre-$block-$arm.txt")
            done
        done
        echo "H5_REAL_SELECTOR_PASS $sym $order"
    done
done
sha256sum -c "$d/inputs.sha256"
