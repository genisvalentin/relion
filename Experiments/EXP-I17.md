---
type: "experiment"
id: "EXP-I17"
title: "Accelerated image deep-copy removal"
issues: ["[[I17]]"]
kind: "parity"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "no-established-gain"
provenance: "reported"
source_shas: ["db4c1775446d1cf32900738ecfe0eeafce2b26c5"]
artifact_paths: ["runs/I17-image-ref"]
---

# Accelerated image deep-copy removal

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I17]]

`wp/I17-image-ref` (`db4c1775`) reads dimensions via const reference without retaining the source. The focused probe independently reproduced two payload copies (37,536 bytes) before the fix and zero after. Native `sm_89` binary inspection found all three production copies gone. Six paired G3/L5 L2 comparisons and twelve controls passed the pad-1 gates. Median expectation: 5.222 → 5.194 s (G3), 1.291 → 1.276 s (L5); median wall: 8.457 → 8.442 s and 4.552 → 4.534 s. No end-to-end gain established; MPI binary built, but MPI runtime and alternate masks not tested. Raw: `runs/I17-image-ref/summary.json` and `README.md`.
