---
type: "experiment"
id: "EXP-T1-ACCURACY"
title: "MPI nominal projection reuse stage and wall comparison"
issues: ["[[I27]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "reported-pass"
performance_verdict: "stage-gain-wall-inconclusive"
provenance: "reported"
paired_n: 3
source_shas: ["9ac12356f6b035b5aadbada939f59aef48b57c2e"]
artifact_paths: ["runs/T1-accuracy-repeat/summary.json", "runs/T1-accuracy-reuse"]
---

# MPI nominal projection reuse stage and wall comparison

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I27]]

Reported accuracy-stage reduction 38.2%; mixed wall deltas. Do not treat the difference of arm medians as median paired wall gain.



Opt-in `RELION_T1_ACCURACY_REUSE=1`, `wp/T1-accuracy-reuse` (`9ac12356`); rank-1 MPI, single-image non-tomographic 2D particles, 3D reference. Same-input audits with and without CTF matched probe arrays, SNR, decisions and estimates by byte fingerprint. Nominal projection calls: **1,084 → 100** (no CTF), **2,791 → 100** (CTF).

Same-binary beta-gal n3/j4 L3 pair: accuracy compute **12.388 → 7.460 s** (−39.8%), total **238.233 → 236.015 s**. Both corrected masked FSC deltas versus control (**+0.00063 / −0.00006 Å**) pass the strict and 0.10 Å gates. One pair with differing host load does not establish repeatable wall gain. Remains opt-in; unsupported paths retain baseline behavior. Raw: `runs/T1-accuracy-reuse/REPORT.md` and per-run artifacts.

**Second timed pair:** Same native binary and 21-iteration trace; both refinements exited 0 and wrote their final half-maps. Accuracy compute **12.036 → 7.714 s** (−35.9%; all 20 measured accuracy calls faster), but launcher wall **236.260 → 240.418 s**. The additive completion-boundary attribution shows **4.323 s less in the accuracy phase**, offset by **6.149 s more in particle dispatch/work** and smaller changes elsewhere. This is attribution, not evidence that reuse caused slower particle dispatch. Start load also differed (1-min load control 7.07, reuse 1.29). Across the first two pairs, the stage saving repeats but wall deltas have opposite signs. The final three-pair verdict follows. No promotion or end-to-end speedup credit. Raw: `runs/T1-accuracy-repeat/*-r2.{log,stages.json}`.

**T1 final replicated verdict (I27).** All three pairs used the same native binary, with complete half-maps. Median rank-1 accuracy compute **12.074 → 7.460 s (−38.2%)**; median launcher wall **236.930 → 236.015 s (−0.39%)**. Paired wall deltas **−2.218, +4.158, −4.956 s**; the small median wall difference is not a repeatable end-to-end gain. All three matched pairs and all six runs versus pinned pad-1 passed both corrected masked FSC limits and historical strict checks. Keep opt-in, no speedup credit. Raw: `runs/T1-accuracy-repeat/{summary.json,paired-gate-r2.txt,paired-gate-r3.txt,gate-vs-pinned.txt}` and `runs/T1-accuracy-reuse/`.
