---
type: "experiment"
id: "EXP-V1-SETUP"
title: "Historical flags and setup-assisted runs"
issues: []
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "not-applicable"
performance_verdict: "setup-excluded"
provenance: "legacy-incomplete"
source_shas: ["ac37b9d83430d4f4ade8265adea1c06aa3f90c16"]
artifact_paths: ["run_fast_refine.sh", "runs/L3x"]
aliases: ["O1", "O2"]
---

# Historical flags and setup-assisted runs

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. Some exact historical arm or build provenance is not recovered.

**Issues:** Historical context (no live issue).

The 137 s annotation combines code, flags, MPS and extra ranks; not a code-only release comparison.



CUDA MPS let 2 follower processes overlap on the GPU (−25 %). 4 followers + MPS reached 137 s with code + S1 + S2, which shows the GPU still has idle capacity at the baseline layout. Not counted.
