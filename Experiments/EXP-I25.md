---
type: "experiment"
id: "EXP-I25"
title: "Multiclass alignment and sanitizer checks"
issues: ["[[I25]]"]
kind: "parity"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["3db84637fba0df26916824c281be44745b8977d8", "99cab9217d100ec1b8dc14034843006ec6f52382"]
artifact_paths: ["runs/I25-align"]
---

# Multiclass alignment and sanitizer checks

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I25]]

`wp/I25-align` (`3db84637`, tests `99cab921`, based on Q5b workspace) aligns transient class slices as well as the reused path. Real odd-translation (`T=21`) two-class workload: 578 pre-fix sanitizer errors; zero in six fixed direct/expanded cases covering workspace on, off, and over-cap fallback. Direct traces confirm simultaneous class-stream work; expanded was sanitizer-tested, not independently traced. All 18 pad-1 comparisons passed. Workspace-off wall medians were 8.368 → 8.293 s (G3) and 4.475 → 4.502 s (L5); no speedup established. Raw: `runs/I25-align/{pad1-score.json,verified-traces-timing.json}`. Not yet integrated.
