---
type: "experiment"
id: "EXP-Q5-TRANSLATION"
title: "Translation reuse upload and decision checks"
issues: ["[[I30]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "no-established-gain"
provenance: "reported"
source_shas: ["0116d71e7ba3784ab060c611c6ade8055d63b36b"]
artifact_paths: ["runs/Q5-translation-reuse"]
---

# Translation reuse upload and decision checks

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I30]]

Opt-in `RELION_Q5_TRANSLATION_REUSE=1`, `wp/Q5-translation-reuse` (`0116d71e`). Native G3/L5 verified 252 phase values bit-for-bit per particle (1,000 per regime); one fewer pooled device allocation and one fewer **1,008-byte H2D** per eligible particle, with unchanged CUDA stream waits. All 34 pad-1 comparisons passed, including skip-rotate and first-CC fallback tests. Median L2 expectation off → on: **5.187 → 5.198 s** (G3), **1.267 → 1.264 s** (L5). Within observed spread; no speedup established. Eligible CUDA mode is one ordinary 2D image/3D reference with one class/body and supported oversampling, with no reuse across particles. No MPI L3 claim. Raw: `runs/Q5-translation-reuse/{README.md,summary.json,trace-summary.json}`.
