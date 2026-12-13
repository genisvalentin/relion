#!/usr/bin/env bash
# Compare the second split-half update in the deliberately truncated order-8 replays.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=$(realpath "${1:?result directory}")
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1
cd "$P"
fail=0
read -r -a syms <<< "${2:-C1 D2}"
for sym in "${syms[@]}"; do
    for arm in off on; do
        R="$D/$sym/$arm"
        if [[ ! -s $R/pp/postprocess.star ]]; then
            mkdir -p "$R/pp"
            /opt/relion-opt-tools/relion-fixed/bin/relion_postprocess --mask MaskCreate/job020/mask.mrc \
                --i "$R/run_it002_half1_class001.mrc" --o "$R/pp/postprocess" \
                --angpix 1.244 --auto_bfac --autob_lowres 10 > "$R/pp/postprocess.log" 2>&1
        fi
        test -s "$R/pp/postprocess.star"
    done
    python3 "$T/tools/fsc_metrics.py" --gate "$D/$sym/off" "$D/$sym/on" | tee "$D/$sym/order8-gate.txt" || fail=1
    grep -q 'strict=PASS' "$D/$sym/order8-gate.txt" || fail=1
done
exit "$fail"
