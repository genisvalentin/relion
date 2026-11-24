---
type: "experiment"
id: "EXP-Q5-INT"
title: "Combined multiclass/copy candidate, workspace off/on"
issues: ["[[I24]]", "[[I25]]", "[[I17]]", "[[I28]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "reported-pass"
performance_verdict: "screen-no-established-gain"
provenance: "reported"
paired_n: 1
source_shas: ["857f12cf69d94cd45cffd7c36222be8bc5ce9868"]
artifact_paths: ["runs/Q5-integration/native", "runs/Q5-integration/workspace-on"]
---

# Combined multiclass/copy candidate, workspace off/on

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I24]] · [[I25]] · [[I17]] · [[I28]]

CPU-only predecessor invalid; no default promotion.



`857f12cf` combines I25 and I17. Native `sm_89`, beta-gal n3/j4, baseline flags, no MPS, workspace off. L3 exit 0 in **235.2 s**; corrected masked FSC crossings **3.0089 / 3.4938 Å**, mean FSC **0.49704**. Versus C1, Δ **−0.00098 / −0.00019 Å**; versus pinned pad-1 baseline, Δ **+0.00026 / −0.00137 Å**. Both gates pass against both references. No new speedup established compared with C1's 234.3 s. The earlier CPU-only attempt is invalid. Raw: `runs/Q5-integration/native/`.

With the same native binary and `RELION_Q5_COARSE_WORKSPACE=1`, L3 exited 0 in **237.3 s**; corrected masked FSC **3.0098 / 3.4937 Å**, mean FSC **0.49736**. Versus workspace off, Δ **+0.00084 / −0.00007 Å**; versus pinned pad-1, Δ **+0.00110 / −0.00144 Å**. Both gates pass against both controls. One run per setting with different host load; no speedup or regression established. Reuse remains opt-in. Raw: `runs/Q5-integration/workspace-on/`.
