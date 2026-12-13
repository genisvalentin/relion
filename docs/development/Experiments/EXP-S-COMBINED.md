---
type: "experiment"
id: "EXP-S-COMBINED"
title: "Ribosome combined angular and post-CC screen"
issues: ["[[I26]]", "[[S1]]", "[[S2]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-30K"
quality_verdict: "reported-fail"
performance_verdict: "quality-failed-no-credit"
provenance: "legacy-incomplete"
paired_n: 1
wall_delta_pct: -11.3
artifact_paths: ["runs/S1S2-ribosome-transfer/angle-0.5-r1"]
aliases: ["I35"]
---

# Ribosome combined angular and post-CC screen

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. Some exact historical arm or build provenance is not recovered.

**Issues:** [[I26]] · [[S1]] · [[S2]]

Same frozen 30k input, binary, mask/reference and MPI layout as the baseline; only `--maximum_angular_sampling 0.5 --auto_resol_angles --post_cc_maxsig` differed. The scoped cap was logged and the finest sampled angle changed from 0.234375° to 0.46875°. Both runs exited 0 with both half-maps. Wall **2803.133 → 2487.088 s (−11.3%)**, 29 → 27 iterations. Corrected masked candidate FSC **3.8091 / 4.9867 Å**: deltas **+0.02915 / +0.17492 Å** and mean FSC delta **−0.00942**. FSC 0.5 failed the **0.10 Å** limit; neither gate passed. The wrapper exited 1 for the quality gate, not MPI/refinement failure. No accepted speedup or default change. Raw: `runs/S1S2-ribosome-transfer/angle-0.5-r1/`.
