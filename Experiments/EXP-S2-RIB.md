---
type: "experiment"
id: "EXP-S2-RIB"
title: "Ribosome isolated post-CC cap"
issues: ["[[S2]]", "[[I26]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-30K"
quality_verdict: "reported-fail"
performance_verdict: "quality-failed-no-credit"
provenance: "legacy-incomplete"
paired_n: 1
wall_delta_pct: -2.88
artifact_paths: ["runs/S2-ribosome-transfer/post-cc-maxsig-r1"]
aliases: ["I36"]
---

# Ribosome isolated post-CC cap

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. Some exact historical arm or build provenance is not recovered.

**Issues:** [[S2]] · [[I26]]

Joined the completed iteration 1–4 particle STARs by image identity: all 30,000 images and half-set assignments match the baseline at every checkpoint. The cap logged exactly once, at iteration 2. Iteration 1 populations were identical (one significant sample per particle). At iteration 2, **14,506 → 0** particles exceeded 100 significant coarse samples and the maximum changed **24,397 → 100**. At iteration 3, **2,066** candidate particles exceeded 100 again, confirming the cap was not sustained. Later counts can differ because the iteration-2 intervention changes refinement state. This verifies scope and engagement, not runtime savings or final-map quality. Raw: `runs/S2-ribosome-transfer/post-cc-maxsig-r1/`.

**Final outcome: quality fail.** Both refinements exited 0 with complete half-maps; wall **2803.133 → 2722.370 s (−2.88%)**, 29 → 27 iterations, finest sampling unchanged at **0.234375°**. Corrected masked crossings **3.8083 / 4.9881 Å** (deltas **+0.02837 / +0.17627 Å**); mean FSC delta **−0.00988**. FSC 0.5 exceeds the 0.10 Å limit. The runner exited 1 on the quality gate, not a refinement error; the missing Ghostscript PDF did not affect maps or FSC metadata. The cap alone can account for a loss of this magnitude on this fixture without angular flags, but this comparison does not qualify S1 alone. A replay of the two-pass log shows the realized angular schedule first diverged at iteration **12** for S2 alone despite the same finest angle, and at **26** in the combined S1/S2 screen. Thus unchanged angular flags are not an unchanged realized schedule. The checker and three passing tests are under `runs/S1-ribosome-transfer/`. No accepted speedup.
