#!/usr/bin/env bash
# A2w BG L3 timing: same harness as runs/I56/l3 (src/wt/I56-int3/tests/i56_l3_layout.sh, n3, j4), two builds,
# order base-r1, a2w-r1, a2w-r2, base-r2 (interleaved + reversed rep 2). Each arm is one invocation because the
# harness takes a single build; every run still takes the shared bench lock + gpu_lock for itself.
set -euo pipefail
T=/opt/relion-opt-tools/testbed; S=$T/src/wt/I56-int3/tests; C=$T/runs/A2w/l3
REF=$T/runs/I56/l3/j4off-r1/run
[[ -f $C/summary.md ]] || echo "| run | updates | schedule | wall_s | fsc0143_A | fsc05_A | mean_fsc_60_120 | d0143 | d05 | dmean | gate 0.10 | strict |" > $C/summary.md
bash $S/i56_l3_layout.sh builds/I56 $REF $C base-r1:4:
bash $S/i56_l3_layout.sh builds/A2w $REF $C a2w-r1:4:
bash $S/i56_l3_layout.sh builds/A2w $REF $C a2w-r2:4:
bash $S/i56_l3_layout.sh builds/I56 $REF $C base-r2:4:
echo L3_DONE
