---
type: "experiment"
id: "EXP-I16"
title: "Helical noise wait and branch smoke"
issues: ["[[I16]]"]
kind: "parity"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["224d55770783ed26c8168a6bf629af9158900a34"]
artifact_paths: ["runs/I16-helical-noise"]
---

# Helical noise wait and branch smoke

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I16]]

`224d5577` adds a stream wait before the host read only on the helical noise-mask path. Native `sm_89` serial and MPI builds verified. The isolated GPU pinned-copy probe returned **1,024/1,024** stale values without a wait and the exact payload with the wait. All CUDA 2D smoke modes passed (helical noise, helical zero, nonhelical noise), including output identity and mode checks on 200 beta-gal particles. The first verifier failed because STAR scalar labels retain their leading underscores, not because RELION failed; the corrected verifier rechecked the existing result before running the controls. This exercises branch conditions, not scientific helical quality. No full helical FSC or performance result. Raw: `runs/I16-helical-noise/{pinned-check.log,smoke-resume.log,smoke/}`.
