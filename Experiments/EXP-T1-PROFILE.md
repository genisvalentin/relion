---
type: "experiment"
id: "EXP-T1-PROFILE"
title: "Fixed-stage native MPI profile"
issues: ["[[T1]]", "[[I49]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "reported-pass"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["1f9f840fbf9a9ab2dc1d264f660f91ee84b77d43"]
artifact_paths: ["runs/T1-fixed-profile"]
---

# Fixed-stage native MPI profile

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[T1]] · [[I49]]

Diagnostics `1f9f840f`, based on `opt/int2`; native sm_89, beta-gal L3, n3/j4, no MPS, unchanged flags. The 232.287 s iteration window includes particle dispatch/work 186.295 s, M-step reconstruction phase 14.544 s, accuracy 12.204 s, setup 7.934 s, and output and temporary writes 4.103 s. The inverse FFT's measured cross-rank union was **4.596 s**, nested within reconstruction. This is stage attribution from one profiled run, not a speedup or a claim that all stage time can be removed. Both FSC gates pass versus C1 and the pinned baseline. Rank-1 accuracy work is the next fixed-stage target; particle work still dominates overall. Raw: `runs/T1-fixed-profile/{REPORT.md,stages.json,L3.log,L3/fixed.rank*.tsv}`.
