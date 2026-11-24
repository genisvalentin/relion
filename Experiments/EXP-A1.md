---
type: "experiment"
id: "EXP-A1"
title: "Live integrated FP32 tracer parity and timing"
issues: ["[[A1]]", "[[I23]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "slower-in-scope"
provenance: "reported"
source_shas: ["89060e499edbf4e0ca99f5c473a8f884ee1af02b", "ac37b9d83430d4f4ade8265adea1c06aa3f90c16"]
artifact_paths: ["runs/A1/README.md"]
---

# Live integrated FP32 tracer parity and timing

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[A1]] · [[I23]]

`wp/A1-fp32` at `89060e49`; base `ac37b9d8`. Native Ada build and production-linked coefficient test pass. In-process same-input diagnostics against K1 direct: G3 12,386,304 scores, max relative error `7.51e-7`; L5 15,792 scores, `1.24e-6`; no nonfinite scores. This is live comparison, not offline L1 replay.

| L2 regime | K1 direct median E-step | A1 median E-step | Pad-1 comparisons |
|---|---:|---:|---|
| G3 | 5.192 s | 6.069 s | 3/3 pass |
| L5 | 1.283 s | 1.355 s | 3/3 pass |

Interleaved sub1000 comparisons with unchanged flags/layout; poses and shifts unchanged. Independent lead rerun (`runs/A1/lead-L5.V6xlOt`) matched 200 particles and passed pad-1 thresholds, with max relative score error `1.33e-6` and no nonfinite scores. Raw artifacts and recipe: `testbed/runs/A1/README.md`, `summary.json`. The default remains K1 direct; no L3 speedup, wider mode coverage or scientific box changes claimed.
