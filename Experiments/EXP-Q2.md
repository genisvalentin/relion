---
type: "experiment"
id: "EXP-Q2"
title: "CUDA diff2 pass bound scoped tests"
issues: ["[[Q2]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "no-established-gain"
provenance: "reported"
source_shas: ["5bbf5c86527e8488d51ff0f1659f683fc78e2c6c"]
artifact_paths: ["runs/Q2-diff2-ceil"]
---

# CUDA diff2 pass bound scoped tests

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[Q2]]

`wp/Q2-diff2-ceil` (`5bbf5c86`), native sm_89. Pass-count regression passed **16/16** (zero, exact multiples, tails, and integer limits); direct coarse/fine and CC kernel tests showed max relative score deviation **3.73e-7**. Legacy coarse real-input replay max relative change was **2.24e-7** (G3) and **1.77e-7** (L5). All six G3/L5 L2 pairs passed their pad-1 gates. The common K1 tiled coarse kernel and the shared soft-mask partitioning helper are untouched. Median wall G3 **8.497 → 8.533 s**; no gain established. Not integrated; no full MPI L3 qualification. Raw: `runs/Q2-diff2-ceil/{README.md,score.json,pass_count_green.log}`.
