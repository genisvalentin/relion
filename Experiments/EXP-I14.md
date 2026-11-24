---
type: "experiment"
id: "EXP-I14"
title: "Significance cutoff production checks"
issues: ["[[I14]]"]
kind: "parity"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["86dedc1ca9c43f5c290a4fd720b88d3448fbb848"]
artifact_paths: ["runs/I14-significance"]
---

# Significance cutoff production checks

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I14]]

`86dedc1c` initializes the scalar to zero where non-CC coarse selection passes a mask instead; CC and fine cutoffs are untouched. The production-path diagnostic's injected NaN sentinel reached the original epilogue in normal, single-hypothesis and no-oversampling cases; all four cases (including CC) passed after the fix. This demonstrates the missing assignment, not naturally occurring NaNs. Uninstrumented serial control and fixed serial/MPI binaries verified native `sm_89`. Pad-1 G3/L5 and CC/single L2 comparisons passed with no pose or shift differences and minimum paired-map FSC ≥ **0.9999999939**. No integrated L3 or speed claim. Raw: `runs/I14-significance/{red.log,green.log,qualification.log,L2/summary.json}`.
