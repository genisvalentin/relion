---
type: "experiment"
id: "EXP-Q6-RIB"
title: "Bounded CTF cache single ribosome transfer pair"
issues: ["[[I40]]", "[[I47]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-30K"
quality_verdict: "reported-pass"
performance_verdict: "screen-no-observed-gain"
provenance: "reported"
paired_n: 1
wall_delta_pct: 0.195
source_shas: ["dd645d207bd51e68df01c51056689026f5703efe"]
artifact_paths: ["runs/Q6-ctf-transfer/plan.json", "runs/Q6-ctf-transfer/input-executable-pins.sha256", "runs/Q6-ctf-transfer/paired-timing.json"]
aliases: ["I41"]
---

# Bounded CTF cache single ribosome transfer pair

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I40]] · [[I47]]

Exact arm argv/env/postprocessing saved in plan.json. MPI pin matches the saved beta-gal qualification digest; tested build SHA inherited from that saved receipt, not inferred from the current branch.



One matched native MPI cache-off/on pair on the frozen 30k ribosome (same executable, n3/j4, no MPS, unchanged scientific settings). Both runs exited 0 and produced both final half-maps. Wall **2817.325 → 2822.814 s (+0.195%)**: the beta-gal gain did not appear in this pair, and a single pair does not establish a regression. Corrected masked FSC **3.7840 → 3.7753 Å (0.143)** and **4.8169 → 4.8103 Å (0.5)**; Δ **−0.00868 / −0.00658 Å**, mean FSC Δ **+0.00051**. Both 0.10 Å and strict checks passed against the same-binary control and historical baseline. No transfer speedup credit or default change. Raw: `runs/Q6-ctf-transfer/{paired-timing.json,same-binary-fsc.txt,historical-fsc.txt}`.
