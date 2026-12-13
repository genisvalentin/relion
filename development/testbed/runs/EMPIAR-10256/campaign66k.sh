#!/usr/bin/env bash
# Wait for the full EMPIAR-10256 fetch, build FIX-TRPV5-66K (all curated particles), hash, run the v6 baseline.
set -uo pipefail
T=/opt/relion-opt-tools/testbed; DS=$T/datasets/EMPIAR-10256
while pgrep -f fetch_subset.py > /dev/null; do sleep 60; done
cd $DS; n=$(ls parts/*.idx | wc -l); echo "fetched micrographs $n"
[ "$n" -ge 1123 ] || { echo "FETCH_INCOMPLETE"; exit 1; }
python3 build_subset.py 1000000 subset66k || exit 1
sha256sum subset66k.mrcs > subset66k.sha256; sha256sum subset66k.star > subset66k-star.sha256
until [ "$(cat /sys/class/power_supply/AC/online)" = 1 ]; do sleep 60; done
cd $T/runs/EMPIAR-10256 && NAME=baseline-66k-r1 FIXTURE=TRPV5-66K SUBSET=subset66k bash baseline.sh
