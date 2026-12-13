---
type: "experiment"
id: "EXP-Q5-CORRECT"
title: "Combined significance cutoff and noise-mask qualification"
issues: ["[[I14]]", "[[I16]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "reported-pass"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["857f12cf69d94cd45cffd7c36222be8bc5ce9868", "d85bcfdf49eb4a346623100df97b1f70f3f7065c"]
artifact_paths: ["runs/Q5-correctness/qualification.log"]
aliases: ["I42"]
---

# Combined significance cutoff and noise-mask qualification

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I14]] · [[I16]]

Control source `857f12cf`; candidate `d85bcfdf` contains the cherry-picked I14/I16 fixes. See `qualification.log` for saved control and candidate digests. This does not imply v1 inclusion or full helical gold-standard output.



`d85bcfdf` contains only those two fixes over `857f12cf`. Native CUDA serial/MPI and hashed controls verified. Fresh workspace-off beta-gal L3 used unchanged n3/j4 pad-1 flags and the pinned input and mask; both runs exited 0 with both half-maps. Fixed corrected masked FSC **3.0097 / 3.4936 Å**; deltas **+0.00015 / +0.00049 Å** versus matched Q5 control and **+0.00101 / −0.00156 Å** versus pinned baseline. Both 0.10 Å and strict checks pass. All three combined CUDA 2D branch smokes passed on the same 200 images: helical noise, helical zero, and nonhelical noise. This is not full helical-map FSC qualification. No default branch change or speedup claim. Raw: `runs/Q5-correctness/{qualification.log,fsc-paired.txt,fsc-pinned.txt,helical-smoke.log}`.
