---
type: "experiment"
id: "EXP-S1-RIB"
title: "Ribosome isolated angular schedule"
issues: ["[[S1]]", "[[I26]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-30K"
quality_verdict: "reported-fail"
performance_verdict: "slower-and-quality-failed"
provenance: "legacy-incomplete"
paired_n: 1
wall_delta_pct: 43.65
artifact_paths: ["runs/S1-ribosome-transfer/angle-0.5-r1"]
aliases: ["I45"]
---

# Ribosome isolated angular schedule

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. Some exact historical arm or build provenance is not recovered.

**Issues:** [[S1]] · [[I26]]

Same binary, fixture, mask/reference and MPI layout; only `--maximum_angular_sampling 0.5 --auto_resol_angles` added. No post-CC cap logged. The two-pass schedule diverged at iteration 13: fine sampling **7.5° → 3.75°** there, with **36,864 → 294,912** fine orientations. Finest sampling over the full run was **0.234375° → 0.46875°**. Both refinements exited 0 with complete half-maps. Despite **29 → 27** iterations, wall **2803.133 → 4026.835 s (+43.65%)**. Corrected masked FSC **3.8137 / 4.9924 Å** (Δ **+0.03382 / +0.18057 Å**; mean FSC Δ **−0.01246**). FSC 0.5 failed the 0.10 Å gate; the launcher exited 1 for quality, not refinement failure. Neither isolated shortcut nor the combination qualifies on this fixture. Raw: `runs/S1-ribosome-transfer/angle-0.5-r1/`.
